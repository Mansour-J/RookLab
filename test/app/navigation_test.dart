import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/app.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/features/board/board_screen.dart';
import 'package:rooklab/features/settings/settings_screen.dart';

import '../support/app.dart';

void main() {
  testWidgets('phones have a bar at the bottom', (tester) async {
    await tester.startApp();
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
  });

  for (final (name, screen, isExtended) in [
    ('a phone held sideways has', Screens.phoneSideways, false),
    ('tablets have', Screens.tablet, false),
    ('desktops have a wide', Screens.desktop, true),
  ]) {
    testWidgets('$name a rail at the side', (tester) async {
      await tester.startApp(screen: screen);
      expect(find.byType(NavigationBar), findsNothing);
      expect(tester.widget<NavigationRail>(find.byType(NavigationRail)).extended, isExtended);
      expect(find.text('RookLab'), isExtended ? findsOneWidget : findsNothing);
    });
  }

  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    testWidgets('leads to every destination and back on a $name', (tester) async {
      await tester.startApp(screen: screen);
      expect(find.byType(BoardScreen), findsOneWidget);
      await tester.openScreen('Settings');
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(BoardScreen), findsNothing);
      await tester.openScreen('Board');
      expect(find.byType(BoardScreen), findsOneWidget);
    });
  }

  testWidgets('can be used with the keyboard', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    for (var i = 0; i < 10 && find.byType(SettingsScreen).evaluate().isEmpty; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final focused = FocusManager.instance.primaryFocus!.context!;
      final isOnSettings = find
          .descendant(of: find.byElementPredicate((e) => e == focused), matching: _settingsLabel)
          .evaluate()
          .isNotEmpty;
      if (isOnSettings) await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
    }
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('a game survives a visit to another screen', (tester) async {
    await tester.startApp();
    await tester.tapMoves(['e2e4']);
    await tester.openScreen('Settings');
    await tester.openScreen('Board');
    expect(tester.currentMove, 'e4');
  });

  testWidgets('a game survives turning and resizing the window', (tester) async {
    await tester.startApp();
    await tester.tapMoves(['e2e4']);
    final position = tester.piecesOnBoard;
    for (final screen in [Screens.phoneSideways, Screens.desktop, Screens.tablet, Screens.phone]) {
      tester.resizeTo(screen);
      await tester.pumpAndSettle();
      expect(tester.piecesOnBoard, position, reason: '$screen');
      expect(tester.currentMove, 'e4', reason: '$screen');
    }
    await tester.tapMoves(['e7e5']);
    expect(tester.currentMove, 'e5');
  });

  testWidgets('the settings stay open when the window is resized', (tester) async {
    await tester.startApp();
    await tester.openScreen('Settings');
    tester.resizeTo(Screens.desktop);
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
  });

  testWidgets('the back button leads to the board first, and then out of the app', (tester) async {
    final exits = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (
      call,
    ) async {
      if (call.method == 'SystemNavigator.pop') exits.add(call);
      return null;
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    await tester.startApp();
    await tester.openScreen('Settings');
    await tester.openLicences();

    Future<void> goBack() async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    await goBack();
    expect(find.byType(SettingsScreen), findsOneWidget);
    await goBack();
    expect(find.byType(BoardScreen), findsOneWidget);
    expect(exits, isEmpty);
    await goBack();
    expect(exits, hasLength(1));
  });

  testWidgets('an unknown address leads to the board', (tester) async {
    await tester.startApp();
    await tester.openScreen('Settings');
    final container = ProviderScope.containerOf(tester.element(find.byType(RookLabApp)));
    container.read(routerProvider).go('/no-such-place');
    await tester.pumpAndSettle();
    expect(find.byType(BoardScreen), findsOneWidget);
  });

  testWidgets('the bar of a phone has only icons, which still have names', (tester) async {
    await tester.startApp();
    expect(find.text('Board').hitTestable(), findsNothing);
    expect(find.text('Settings').hitTestable(), findsNothing);
    final labels = find.text('Settings').evaluate().length;
    await tester.longPress(find.byIcon(Icons.settings_outlined));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Settings'), findsNWidgets(labels + 1));
  });

  testWidgets('nothing moves when the system asks to reduce motion', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
      disableAnimations: true,
    );
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await tester.startApp();
    await tester.tap(find.byIcon(Icons.settings_outlined));
    await tester.pump();
    await tester.pump();
    final fade = tester.widgetList<FadeTransition>(
      find.ancestor(of: find.byType(SettingsScreen), matching: find.byType(FadeTransition)),
    );
    expect(fade, isNotEmpty);
    expect(fade.map((transition) => transition.opacity.value), everyElement(1));
  });
}

final _settingsLabel = find.text('Settings');
