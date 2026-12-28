import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/app.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/features/board/board_screen.dart';
import 'package:rooklab/features/board/editor_screen.dart';
import 'package:rooklab/features/games/games_screen.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/play/play_screen.dart';
import 'package:rooklab/features/settings/settings_screen.dart';
import 'package:rooklab/features/training/training_screen.dart';
import 'package:rooklab/features/training/traps_screen.dart';
import 'package:rooklab/notation/move_list.dart';
import 'package:rooklab/updates/update_installer.dart';

import '../support/app.dart';
import '../support/games.dart';
import '../support/updates.dart';

/// Fails when the app starts.
class _BrokenInstaller extends FakeInstaller {
  @override
  Future<void> start() async => throw const UpdateException(UpdateProblem.broken);
}

void main() {
  testWidgets('starts even if an update has left something broken behind', (tester) async {
    await tester.startApp(updateInstaller: _BrokenInstaller());
    expect(tester.takeException(), isA<UpdateException>());
    expect(find.byType(BoardScreen), findsOneWidget);
  });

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
      await tester.startApp(screen: screen, onBoard: false);
      expect(find.byType(TrainingScreen), findsOneWidget);
      await tester.openScreen('Settings');
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.byType(TrainingScreen), findsNothing);
      for (final (name, page) in [
        ('Play', PlayScreen),
        ('Games', GamesScreen),
        ('Training', TrainingScreen),
      ]) {
        await tester.openScreen(name);
        expect(find.byType(page), findsOneWidget);
      }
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
    await tester.openBoard();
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

  testWidgets('the back button leads to the first page, and then out of the app', (tester) async {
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

    await tester.startApp(onBoard: false);
    await tester.openScreen('Settings');
    await tester.openLicences();

    Future<void> goBack() async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    await goBack();
    expect(find.byType(SettingsScreen), findsOneWidget);
    await goBack();
    expect(find.byType(TrainingScreen), findsOneWidget);
    expect(exits, isEmpty);
    await goBack();
    expect(exits, hasLength(1));
  });

  testWidgets('an unknown address leads to the first page', (tester) async {
    await tester.startApp();
    await tester.openScreen('Settings');
    final container = ProviderScope.containerOf(tester.element(find.byType(RookLabApp)));
    container.read(routerProvider).go('/no-such-place');
    await tester.pumpAndSettle();
    expect(find.byType(TrainingScreen), findsOneWidget);
  });

  group('the board', () {
    Future<void> goBack(WidgetTester tester) async {
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
    }

    for (final (name, leave) in [
      ('its button', (WidgetTester tester) => tester.tapAndSettle(_leave)),
      ('the back button of the system', goBack),
    ]) {
      testWidgets('leads back to the page that opened it with $name', (tester) async {
        await tester.startApp(onBoard: false);
        final id = tester.addOperaGame();
        await tester.openScreen('Games');
        await tester.openAt('/games/other/game/$id');
        await tester.chooseTab('Moves');
        await tester.chooseFromMenu('Open on the board');
        expect(find.byType(BoardScreen), findsOneWidget);
        expect(tester.selectedDestination, 'Games');
        await leave(tester);
        expect(find.byType(ReportScreen), findsOneWidget);
        // As it was left.
        expect(find.byType(MoveList), findsOneWidget);

        // From the editor it leads to the board first.
        await tester.openAt('/board/editor');
        await goBack(tester);
        expect(find.byType(BoardScreen), findsOneWidget);
        await leave(tester);
        expect(find.byType(ReportScreen), findsOneWidget);
      });
    }

    testWidgets('gives way to the page that is selected', (tester) async {
      await tester.startApp(onBoard: false);
      await tester.openAt('/training/traps');
      await tester.openBoard();
      await tester.openScreen('Training');
      expect(find.byType(TrapsScreen), findsOneWidget, reason: 'the page is still open');
      await tester.openScreen('Training');
      expect(find.byType(TrainingScreen), findsOneWidget);
    });

    testWidgets('is as it was left after a restart', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['e2e4']);
      await tester.startApp(onBoard: false);
      expect(find.byType(TrainingScreen), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Board'));
      await tester.tapAndSettle(find.text('Go on with the last game'));
      expect(tester.currentMove, 'e4');
      await tester.tapAndSettle(_leave);
      expect(find.byType(TrainingScreen), findsOneWidget);
    });

    for (final page in ['Training', 'Games']) {
      testWidgets('can be opened in every way from $page', (tester) async {
        await tester.startApp(onBoard: false);
        Future<void> choose(String item) async {
          await tester.openScreen(page);
          await tester.tapAndSettle(find.byTooltip('Board'));
          await tester.tapAndSettle(find.text(item));
        }

        await tester.openScreen(page);
        await tester.tapAndSettle(find.byTooltip('Board'));
        expect(find.text('Go on with the last game'), findsNothing);
        await tester.tapAndSettle(find.text('New board'));
        await tester.tapMoves(['e2e4']);

        await choose('Load a game or position');
        await tester.tapAndSettle(find.text('Cancel'));
        expect(find.byType(BoardScreen), findsNothing);
        await choose('Load a game or position');
        await tester.enterText(find.byType(TextField), '1. d4 d5');
        await tester.pumpAndSettle();
        await tester.tapAndSettle(find.text('Load'));
        expect(find.text('d4'), findsOneWidget);

        await choose('New board');
        expect(find.text('d4'), findsNothing);
        // Nothing is lost.
        await tester.tapAndSettle(find.byTooltip('Undo'));
        expect(find.text('d4'), findsOneWidget);

        await choose('Set up a position');
        expect(find.byType(EditorScreen), findsOneWidget);
      });
    }
  });

  testWidgets('the bar of a phone has only icons, which still have names', (tester) async {
    await tester.startApp();
    expect(find.text('Training').hitTestable(), findsNothing);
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

final _leave = find.byTooltip('Back to where you were');

extension on WidgetTester {
  /// What the bar of a phone marks.
  String get selectedDestination {
    final bar = widget<NavigationBar>(find.byType(NavigationBar));
    return (bar.destinations[bar.selectedIndex] as NavigationDestination).label;
  }
}
