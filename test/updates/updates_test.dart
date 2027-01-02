import 'dart:async';
import 'dart:io';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/updates/app_release.dart';
import 'package:rooklab/updates/update_installer.dart';
import 'package:rooklab/updates/updates.dart';

import '../support/updates.dart';
import '../support/web.dart';

/// Has a real place for the package, or a reason not to go on.
class _Installer extends FakeInstaller {
  _Installer(this.place);

  final File place;
  Exception? placeProblem;
  Exception? packageProblem;

  @override
  Future<File> placeFor(String package) async => placeProblem == null ? place : throw placeProblem!;

  @override
  Future<void> prepare(File package, Version version) async {
    if (packageProblem case final problem?) throw problem;
    await super.prepare(package, version);
  }
}

/// Something in the app that does not want it to end.
class _StaysOpen with WidgetsBindingObserver {
  @override
  Future<AppExitResponse> didRequestAppExit() async => AppExitResponse.cancel;
}

void main() {
  late _Installer installer;
  late ProviderContainer container;
  late List<Uri> fetched;

  setUp(() {
    final folder = Directory.systemTemp.createTempSync('rooklab-updates');
    addTearDown(() => folder.deleteSync(recursive: true));
    installer = _Installer(File('${folder.path}/package'));
    fetched = [];
    final web = FakeWeb()..pages.addAll(releasePages('10.0.0'));
    container = ProviderContainer(
      overrides: [
        updateInstallerProvider.overrideWithValue(installer),
        getTextProvider.overrideWithValue(web.getText),
        fetchPackageProvider.overrideWithValue((address) {
          fetched.add(address);
          return Stream.value([1, 2, 3]);
        }),
      ],
    );
    addTearDown(container.dispose);
  });

  Updates updates() => container.read(updatesProvider.notifier);

  /// Goes on when the update has come this far.
  Future<T> reach<T extends UpdateStatus>() {
    final reached = Completer<T>();
    final listening = container.listen(updatesProvider, (_, status) {
      if (status is T && !reached.isCompleted) reached.complete(status);
    }, fireImmediately: true);
    return reached.future.whenComplete(listening.close);
  }

  Future<void> update() async {
    await updates().check('1.0.0');
    updates().update();
  }

  test('a package that has arrived before is not downloaded again', () async {
    installer.place.writeAsBytesSync([1, 2, 3]);
    await update();
    await reach<UpdateReady>();
    await pumpEventQueue();
    expect(fetched, isEmpty);
    expect(installer.asked, ['prepare 10.0.0', 'install']);
  });

  test('another file in its place is replaced, even if it is as large', () async {
    installer.place.writeAsBytesSync([1, 2, 4]);
    await update();
    await reach<UpdateReady>();
    expect(fetched, hasLength(1));
    expect(installer.place.readAsBytesSync(), [1, 2, 3]);
  });

  for (final (name, exception, problem) in [
    ('there is no room', const FileSystemException('No space'), UpdateProblem.notSaved),
    ('the system says no', PlatformException(code: 'failed'), UpdateProblem.refused),
  ]) {
    test('says so if $name, and can try again', () async {
      installer.placeProblem = exception;
      await update();
      expect((await reach<UpdateFailed>()).problem, problem);
      installer
        ..placeProblem = null
        ..packageProblem = exception;
      updates().update();
      await reach<UpdateArriving>();
      expect((await reach<UpdateFailed>()).problem, problem);
      installer.packageProblem = null;
      updates().update();
      await reach<UpdateReady>();
    });
  }

  test('nothing is installed if the app has a reason to stay open', () async {
    final observer = _StaysOpen();
    WidgetsBinding.instance.addObserver(observer);
    await update();
    await reach<UpdateReady>();
    await pumpEventQueue();
    WidgetsBinding.instance.removeObserver(observer);
    expect(installer.asked, isNot(contains('install')));
    expect((container.read(updatesProvider) as UpdateReady).isInstalling, isFalse);

    installer.installing.complete(true);
    await updates().install();
    expect(installer.asked, contains('install'));
  });
}
