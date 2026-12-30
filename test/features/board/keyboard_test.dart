import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';

import '../../support/app.dart';
import '../../support/chess.dart';

const _left = LogicalKeyboardKey.arrowLeft;
const _right = LogicalKeyboardKey.arrowRight;
const _up = LogicalKeyboardKey.arrowUp;
const _down = LogicalKeyboardKey.arrowDown;
const _shift = LogicalKeyboardKey.shiftLeft;

final _iconNames = {
  Icons.undo: 'undo',
  Icons.more_vert: 'more',
  Icons.first_page: 'start',
  Icons.chevron_left: 'back',
  Icons.chevron_right: 'forward',
  Icons.last_page: 'end',
  Icons.swap_vert: 'flip',
  Icons.draw_outlined: 'draw',
  Icons.memory: 'engine',
  Icons.arrow_back: 'leave',
  Icons.play_circle_outline: 'Play',
  Icons.query_stats: 'analyse',
  Icons.list_alt: 'Games',
  Icons.menu_book_outlined: 'Books',
  Icons.school: 'Training',
  Icons.settings_outlined: 'Settings',
};

final _game = Game().playAll(['e2e4', 'e7e5', 'g1f3', 'b8c6']);

/// The key to hold for a command.
LogicalKeyboardKey get _command => defaultTargetPlatform == TargetPlatform.macOS
    ? LogicalKeyboardKey.metaLeft
    : LogicalKeyboardKey.controlLeft;

void main() {
  testWidgets('steps through the game', variant: desktops, (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.show(_game);
    await tester.pressKey(_left);
    expect(tester.currentMove, '♞f3');
    await tester.pressKey(_left);
    expect(tester.currentMove, 'e5');
    await tester.pressKey(_right);
    expect(tester.currentMove, '♞f3');

    final isMac = defaultTargetPlatform == TargetPlatform.macOS;
    await (isMac ? tester.pressKey(_left, [_command]) : tester.pressKey(LogicalKeyboardKey.home));
    expect(tester.currentMove, isNull);
    await (isMac ? tester.pressKey(_right, [_command]) : tester.pressKey(LogicalKeyboardKey.end));
    expect(tester.currentMove, '♞c6');
  });

  testWidgets('undoes, redoes, flips and starts over', variant: desktops, (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.tapMoves(['e2e4', 'c7c5']);
    await tester.pressKey(LogicalKeyboardKey.keyZ, [_command]);
    expect(tester.currentMove, 'e4');
    await tester.pressKey(LogicalKeyboardKey.keyZ, [_command, _shift]);
    expect(tester.currentMove, 'c5');

    await tester.pressKey(LogicalKeyboardKey.keyF, [_command]);
    expect(tester.orientation, Side.black);
    await tester.pressKey(LogicalKeyboardKey.keyN, [_command]);
    expect(find.text('The moves will appear here'), findsOneWidget);
    await tester.pressKey(LogicalKeyboardKey.keyZ, [_command]);
    expect(tester.currentMove, 'c5');
  });

  testWidgets(
    'also redoes with Ctrl+Y on Windows',
    variant: TargetPlatformVariant.only(TargetPlatform.windows),
    (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.tapMoves(['e2e4']);
      await tester.pressKey(LogicalKeyboardKey.keyZ, [_command]);
      expect(tester.currentMove, isNull);
      await tester.pressKey(LogicalKeyboardKey.keyY, [_command]);
      expect(tester.currentMove, 'e4');
    },
  );

  testWidgets('keeps stepping while a key is held down', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.show(_game);
    await tester.sendKeyDownEvent(_left);
    await tester.sendKeyRepeatEvent(_left);
    await tester.sendKeyRepeatEvent(_left);
    await tester.sendKeyUpEvent(_left);
    await tester.pumpAndSettle();
    expect(tester.currentMove, 'e4');
  });

  testWidgets('works after a visit to another screen, and not during it', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.show(_game);
    await tester.openScreen('Settings');
    await tester.pressKey(_left);
    await tester.openBoard();
    expect(tester.currentMove, '♞c6');
    await tester.pressKey(_left);
    expect(tester.currentMove, '♞f3');
  });

  testWidgets('works after using the mouse and the menu', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.show(_game);
    await tester.tapAndSettle(find.byTooltip('Previous move'));
    await tester.pressKey(_left);
    expect(tester.currentMove, 'e5');

    await tester.tapAndSettle(find.byTooltip('More'));
    await tester.tapAndSettle(find.text('Delete from this move on'));
    expect(tester.currentMove, 'e4');
    await tester.pressKey(_left);
    expect(tester.currentMove, isNull);

    await tester.tapAndSettle(find.byTooltip('More'));
    await tester.pressKey(LogicalKeyboardKey.escape);
    await tester.pressKey(_right);
    expect(tester.currentMove, 'e4');
  });

  testWidgets('works while the focus is on a button', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.show(_game);
    await tester.pressKey(LogicalKeyboardKey.tab);
    await tester.pressKey(LogicalKeyboardKey.tab);
    await tester.pressKey(_left);
    expect(tester.currentMove, '♞f3');
    // The button is still the one that the focus was on: Undo, which goes back to an empty board.
    await tester.pressKey(LogicalKeyboardKey.enter);
    expect(find.text('The moves will appear here'), findsOneWidget);
  });

  testWidgets('leads to the variations and back', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.show(readGame('1. e4 e5 (1... c5 2. Nf3) (1... e6) 2. Nc3').game);
    await tester.pressKey(_right);
    await tester.pressKey(_down);
    expect(tester.currentMove, 'e4', reason: 'there is no other first move');
    await tester.pressKey(_right);
    await tester.pressKey(_down);
    expect(tester.currentMove, '1… c5');
    await tester.pressKey(_down);
    await tester.pressKey(_down);
    expect(tester.currentMove, '1… e6');
    await tester.pressKey(_up);
    await tester.pressKey(_right);
    expect(tester.currentMove, '2. ♞f3');
    await tester.pressKey(_left);
    await tester.pressKey(_up);
    await tester.pressKey(_up);
    expect(tester.currentMove, 'e5');
  });

  testWidgets('has a list of all shortcuts', variant: desktops, (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.pressKey(LogicalKeyboardKey.f1);
    final isMac = defaultTargetPlatform == TargetPlatform.macOS;
    for (final (label, keys) in [
      ('Previous move', '←'),
      ('Next variation', '↓'),
      ('To the start', isMac ? '⌘←' : 'Home'),
      ('Undo', isMac ? '⌘Z' : 'Ctrl+Z'),
      ('Redo', isMac ? '⇧⌘Z' : 'Ctrl+Y'),
      ('Copy the position (FEN)', isMac ? '⇧⌘C' : 'Ctrl+Shift+C'),
    ]) {
      final row = find.ancestor(of: find.text(label), matching: find.byType(Row));
      expect(
        find.descendant(of: row, matching: find.text(keys)),
        findsOneWidget,
        reason: label,
      );
    }
    await tester.tapAndSettle(find.text('Close'));
    expect(find.byType(AlertDialog), findsNothing);

    await tester.chooseFromMenu('Keyboard shortcuts');
    expect(find.byType(AlertDialog), findsOneWidget);
  });

  testWidgets('is not mentioned on a phone', (tester) async {
    await tester.startApp();
    expect(find.byTooltip('Previous move'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('More'));
    expect(find.text('Keyboard shortcuts'), findsNothing);
    expect(find.textContaining('Ctrl'), findsNothing);
  });

  testWidgets('reaches every button with the Tab key, and passes by the moves', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.show(_game.back());
    final stops = <String>[];
    for (var i = 0; i < 18; i++) {
      await tester.pressKey(LogicalKeyboardKey.tab);
      final focused = find.byElementPredicate(
        (element) => element == FocusManager.instance.primaryFocus!.context,
      );
      final icon = tester.widget<Icon>(find.descendant(of: focused, matching: find.byType(Icon)));
      stops.add(icon.semanticLabel ?? _iconNames[icon.icon] ?? '${icon.icon}');
    }
    expect(stops, [
      'leave',
      'undo',
      'more',
      'analyse',
      'draw',
      'start',
      'back',
      'forward',
      'end',
      'flip',
      'engine',
      'Training',
      'Play',
      'Games',
      'Books',
      'Settings',
      'leave',
      'undo',
    ]);
  });
}
