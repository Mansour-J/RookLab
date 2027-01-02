import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/updates/app_release.dart';
import 'package:rooklab/updates/update_installer.dart';

import '../support/app.dart';
import '../support/updates.dart';
import '../support/web.dart';

/// Answers only when the test says so.
class _SlowWeb extends FakeWeb {
  final answer = Completer<void>();

  @override
  Future<String> getText(Uri address, {String accept = ''}) async {
    await answer.future;
    return super.getText(address, accept: accept);
  }
}

void main() {
  const title = 'Update to the Latest Version to Continue';
  const button = 'Update for Free';
  late FakeSite site;
  late FakeInstaller installer;

  Future<void> start(
    WidgetTester tester, {
    String version = '10.0.0',
    List<String> packages = packageNames,
    FakeWeb? internet,
    ByHand? byHand,
    Size screen = Screens.phone,
    bool isForPlay = false,
  }) {
    site = FakeSite();
    installer = FakeInstaller(byHand: byHand);
    return tester.startApp(
      screen: screen,
      onBoard: false,
      internet: (internet ?? FakeWeb())..pages.addAll(releasePages(version, packages: packages)),
      updateInstaller: installer,
      overrides: [...site.overrides, if (isForPlay) offersUpdatesProvider.overrideWithValue(false)],
    );
  }

  /// Tries whatever closes other dialogs, or leads somewhere else.
  Future<void> tryToGetPast(WidgetTester tester) async {
    Future<void> letPass() async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text(title).hitTestable(), findsOneWidget);
    }

    await tester.tapAt(const Offset(5, 5));
    await letPass();
    await tester.binding.handlePopRoute();
    await letPass();
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await letPass();
    // As a link does, or something in the app.
    final router = tester.container().read(routerProvider);
    for (final location in ['/settings/sounds', '/board', '/']) {
      router.go(location);
      await letPass();
    }
  }

  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    testWidgets('there is no way past a new version on a $name', (tester) async {
      await start(tester, screen: screen);
      expect(find.text(title), findsOneWidget);
      expect(find.text('Version 10.0.0 is available'), findsOneWidget);
      expect(find.textContaining('You have $appVersion'), findsOneWidget);
      expect(find.byType(CloseButton), findsNothing);
      await tryToGetPast(tester);

      await tester.ensureVisible(find.text(button));
      await tester.tap(find.text(button));
      await tester.pump();
      await tester.pump();
      expect(find.text('Downloading version 10.0.0'), findsOneWidget);
      expect(find.byType(ButtonStyleButton).hitTestable(), findsNothing);
      await tryToGetPast(tester);

      site.arriving.add([1, 2, 3]);
      unawaited(site.arriving.close());
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump();
      expect(installer.asked.last, 'install');
      expect(find.text('Installing the new version'), findsOneWidget);
      await tryToGetPast(tester);

      installer.installing.completeError(const UpdateException(UpdateProblem.notReplaced));
      await tester.pumpAndSettle();
      expect(find.textContaining('could not be replaced'), findsOneWidget);
      await tryToGetPast(tester);
      expect(find.text('Try again').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('asks again at the next start', (tester) async {
    await start(tester);
    expect(find.text(title), findsOneWidget);
    await start(tester);
    expect(find.text(title), findsOneWidget);
  });

  testWidgets('comes back if a page below closes it', (tester) async {
    await start(tester);
    Navigator.of(tester.element(find.text(title))).pop();
    await tester.pumpAndSettle();
    expect(find.text(title), findsOneWidget);
    await tryToGetPast(tester);
  });

  testWidgets('a version that the user has looked for has to be installed too', (tester) async {
    final internet = FakeWeb()..problem = OnlineProblem.notConnected;
    await start(tester, internet: internet);
    expect(find.text(title), findsNothing);
    await tester.openAt('/settings/updates');
    internet.problem = null;
    await tester.tapAndSettle(find.text('Check for updates'));
    expect(find.text(button), findsOneWidget);
    await tryToGetPast(tester);
  });

  for (final byHand in [ByHand.system, ByHand.folder]) {
    testWidgets('leads to the page because of: ${byHand.name}', (tester) async {
      await start(tester, byHand: byHand);
      expect(find.text(title), findsOneWidget);
      await tester.tapAndSettle(find.text(button));
      expect('${site.opened.single}', endsWith('/tag/v10.0.0'));
      await tryToGetPast(tester);
    });
  }

  for (final problem in OnlineProblem.values) {
    testWidgets('says nothing if the answer is ${problem.name}', (tester) async {
      final internet = FakeWeb()..problem = problem;
      await start(tester, internet: internet);
      expect(internet.asked, [latestReleaseAddress]);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.openAt('/settings/updates');
      expect(find.text('RookLab $appVersion is installed'), findsOneWidget);
    });
  }

  testWidgets('says nothing if something else answers, such as the page of a hotel', (
    tester,
  ) async {
    await tester.startApp(
      onBoard: false,
      internet: FakeWeb()..pages['$latestReleaseAddress'] = '<html>Welcome</html>',
    );
    expect(find.byType(AlertDialog), findsNothing);
  });

  for (final version in [appVersion, '0.9.9']) {
    testWidgets('says nothing about version $version', (tester) async {
      await start(tester, version: version);
      expect(find.byType(AlertDialog), findsNothing);
    });
  }

  for (final byHand in [ByHand.store, ByHand.development]) {
    testWidgets('locks nobody out who cannot get it because of: ${byHand.name}', (tester) async {
      await start(tester, byHand: byHand);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.openAt('/settings/updates');
      expect(find.text('Version 10.0.0 is available'), findsOneWidget);
    });
  }

  testWidgets('locks nobody out if there is no package for the device', (tester) async {
    await start(tester, packages: packageNames.sublist(0, 2));
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('does not even ask in the package for Google Play', (tester) async {
    await start(tester, isForPlay: true);
    expect(web.asked, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('waits for another dialog to close', (tester) async {
    final internet = _SlowWeb();
    await start(tester, internet: internet);
    await tester.openScreen('Games');
    await tester.tapAndSettle(find.text('Add a player'));
    internet.answer.complete();
    await tester.pumpAndSettle();
    expect(find.text(title), findsNothing);
    await tester.tapAndSettle(find.text('Cancel'));
    expect(find.text(title), findsOneWidget);
  });
}
