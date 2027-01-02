import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/updates/android_installer.dart';
import 'package:rooklab/updates/app_release.dart';
import 'package:rooklab/updates/update_installer.dart';

class _Stat extends Fake implements FileStat {
  _Stat(this.modified);

  @override
  final DateTime modified;
}

void main() {
  const package = 'RookLab-android.apk';
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory cache;
  late AndroidInstaller installer;
  late List<MethodCall> calls;

  setUp(() {
    cache = Directory.systemTemp.createTempSync('rooklab-android');
    addTearDown(() => cache.deleteSync(recursive: true));
    installer = AndroidInstaller(cache);
    calls = [];
  });

  /// What the other side of the channel does.
  void androidAnswers(Object? Function() answer) {
    messenger.setMockMethodCallHandler(updatesChannel, (call) async {
      calls.add(call);
      return answer();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(updatesChannel, null));
  }

  Matcher failsWith(UpdateProblem problem) =>
      throwsA(isA<UpdateException>().having((it) => it.problem, 'problem', problem));

  test('takes the package for the same processors as this app', () async {
    androidAnswers(
      () => {
        'installer': 'com.android.shell',
        'processors': ['arm64-v8a'],
      },
    );
    expect(await installer.plan(), (package: 'RookLab-android-arm64.apk', byHand: null));
    expect(calls.single.method, 'describe');
  });

  test('leaves the update to the store that installed the app', () async {
    androidAnswers(
      () => {
        'installer': 'org.fdroid.fdroid',
        'processors': ['arm64-v8a'],
      },
    );
    expect(await installer.plan(), (package: null, byHand: ByHand.store));
  });

  test('takes the package for all processors if Android does not say more', () async {
    androidAnswers(() => {'installer': null, 'processors': null});
    expect(await installer.plan(), (package: package, byHand: null));
  });

  group('what was downloaded', () {
    Future<File> download() async =>
        (await installer.placeFor(package))..writeAsStringSync('package');

    Future<void> startAfter(Duration age) => IOOverrides.runZoned(
      // A new one, like when the app is opened again.
      () => AndroidInstaller(cache).start(),
      statSync: (_) => _Stat(DateTime.now().subtract(age)),
    );

    test('has its place in the cache', () async {
      final file = await download();
      expect(file.path, startsWith(cache.path));
      expect(file.uri.pathSegments.last, package);
    });

    test('is still there if Android has closed the app in between', () async {
      final file = await download();
      final next = AndroidInstaller(cache);
      await next.start();
      await next.confirm();
      expect(file.existsSync(), isTrue);
      await startAfter(const Duration(minutes: 59));
      expect(file.existsSync(), isTrue);
    });

    test('is deleted after an hour', () async {
      final file = await download();
      await startAfter(const Duration(minutes: 61));
      expect(file.existsSync(), isFalse);
      expect(cache.listSync(), isEmpty);
    });

    test('need not be there', () async {
      await installer.start();
      expect(cache.listSync(), isEmpty);
    });
  });

  test('has Android check that it is the right version', () async {
    final file = await installer.placeFor(package);
    androidAnswers(() => true);
    await installer.prepare(file, const Version(1, 10, 0));
    expect(calls.single.method, 'check');
    expect(calls.single.arguments, {'path': file.path, 'version': '1.10.0'});
  });

  for (final answer in [false, null]) {
    test('refuses a package if Android says $answer', () async {
      final file = await installer.placeFor(package);
      androidAnswers(() => answer);
      await expectLater(
        installer.prepare(file, const Version(1, 10, 0)),
        failsWith(UpdateProblem.wrongFile),
      );
    });
  }

  group('installing', () {
    late File file;
    setUp(() async {
      file = await installer.placeFor(package);
      androidAnswers(() => true);
      await installer.prepare(file, const Version(1, 10, 0));
      calls.clear();
    });

    test('is up to Android, which does not need the app to end', () async {
      expect(await installer.install(), isTrue);
      expect(calls.single.method, 'install');
      expect(calls.single.arguments, {'path': file.path});
      expect(installer.restarts, isFalse);
    });

    test('does not happen if the user says no, who can be asked again', () async {
      androidAnswers(() => false);
      expect(await installer.install(), isFalse);
      androidAnswers(() => true);
      expect(await installer.install(), isTrue);
    });

    // These are in Updates.kt.
    for (final (code, problem) in [
      ('refused', UpdateProblem.refused),
      ('failed', UpdateProblem.refused),
      ('blocked', UpdateProblem.blocked),
      ('conflict', UpdateProblem.conflict),
      ('incompatible', UpdateProblem.incompatible),
      ('invalid', UpdateProblem.wrongFile),
      ('storage', UpdateProblem.notSaved),
    ]) {
      test('fails if Android refuses the package: $code', () async {
        androidAnswers(() => throw PlatformException(code: code, message: 'In some language'));
        await expectLater(installer.install(), failsWith(problem));
      });
    }
  });
}
