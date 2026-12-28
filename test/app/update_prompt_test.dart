import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/blinking.dart';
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
  const title = 'There is a new version, for free';
  late FakeSite site;

  Future<void> start(
    WidgetTester tester, {
    String version = '10.0.0',
    FakeWeb? internet,
    ByHand? byHand,
    Size screen = Screens.phone,
    bool isForPlay = false,
  }) {
    site = FakeSite();
    return tester.startApp(
      screen: screen,
      onBoard: false,
      internet: (internet ?? FakeWeb())..pages.addAll(releasePages(version)),
      updateInstaller: FakeInstaller(byHand: byHand),
      overrides: [...site.overrides, if (isForPlay) offersUpdatesProvider.overrideWithValue(false)],
    );
  }

  Finder blinking(String button) =>
      find.descendant(of: find.byType(Blinking), matching: find.text(button)).hitTestable();

  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    testWidgets('leads to the button for the update on a $name', (tester) async {
      await start(tester, screen: screen);
      expect(find.text(title), findsOneWidget);
      expect(find.textContaining('RookLab 10.0.0 is available'), findsOneWidget);
      expect(find.textContaining('You have $appVersion'), findsOneWidget);

      await tester.tap(find.text('Update for free'));
      // Not until it has settled: by then it no longer blinks.
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 20));
      }
      expect(find.text(title), findsNothing);
      expect(blinking('Update'), findsOneWidget);
      final opacity = find.descendant(
        of: find.byType(Blinking),
        matching: find.byType(FadeTransition),
      );
      final seen = <double>[];
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        seen.add(tester.widget<FadeTransition>(opacity.first).opacity.value);
      }
      expect(seen.reduce((a, b) => a < b ? a : b), lessThan(0.4));
      expect(seen.reduce((a, b) => a > b ? a : b), greaterThan(0.9));

      // It ends by itself, and can still be seen.
      await tester.pumpAndSettle();
      expect(tester.widget<FadeTransition>(opacity.first).opacity.value, 1);
      expect(blinking('Update'), findsOneWidget);

      await tester.tap(find.text('Update'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Downloading version 10.0.0'), findsOneWidget);
      expect(find.byType(Blinking), findsNothing);
    });
  }

  testWidgets('finds the button when the settings are open already', (tester) async {
    final internet = _SlowWeb();
    await start(tester, internet: internet);
    expect(find.text(title), findsNothing);
    await tester.openScreen('Settings');
    internet.answer.complete();
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Update for free'));
    expect(blinking('Update'), findsOneWidget);
  });

  testWidgets('does not blink if the user wants less motion', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await start(tester);
    await tester.tapAndSettle(find.text('Update for free'));
    expect(blinking('Update'), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('stays on the old version, and asks again at the next start', (tester) async {
    await start(tester);
    await tester.tapAndSettle(find.text('Stay on the old version'));
    expect(find.text(title), findsNothing);
    await tester.openScreen('Settings');
    await tester.openScreen('Training');
    expect(find.text(title), findsNothing);
    expect(find.byType(Blinking), findsNothing);
    await start(tester);
    expect(find.text(title), findsOneWidget);
  });

  testWidgets('leads to the page where the app cannot replace itself', (tester) async {
    await start(tester, byHand: ByHand.system);
    await tester.tapAndSettle(find.text('Update for free'));
    await tester.tapAndSettle(blinking('Open its page'));
    expect(site.opened, hasLength(1));
    expect(find.byType(Blinking), findsNothing);
  });

  for (final problem in OnlineProblem.values) {
    testWidgets('says nothing if the answer is ${problem.name}', (tester) async {
      final internet = FakeWeb()..problem = problem;
      await start(tester, internet: internet);
      expect(internet.asked, [latestReleaseAddress]);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.openScreen('Settings');
      await tester.scrollUntilVisible(
        find.text('Check for updates'),
        300,
        scrollable: find.byType(Scrollable).last,
      );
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

  testWidgets('says nothing if this is the newest version', (tester) async {
    await start(tester, version: appVersion);
    expect(find.byType(AlertDialog), findsNothing);
  });

  for (final byHand in [ByHand.store, ByHand.development]) {
    testWidgets('says nothing if it is by hand because of: ${byHand.name}', (tester) async {
      await start(tester, byHand: byHand);
      expect(find.byType(AlertDialog), findsNothing);
    });
  }

  testWidgets('does not even ask in the package for Google Play', (tester) async {
    await start(tester, isForPlay: true);
    expect(web.asked, isEmpty);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('waits for another dialog to close', (tester) async {
    final internet = _SlowWeb();
    await start(tester, internet: internet);
    await tester.openScreen('Games');
    await tester.tapAndSettle(find.byTooltip('Add a player'));
    internet.answer.complete();
    await tester.pumpAndSettle();
    expect(find.text(title), findsNothing);
    await tester.tapAndSettle(find.text('Cancel'));
    expect(find.text(title), findsOneWidget);
  });
}
