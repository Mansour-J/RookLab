// F1 on every page lists the keys that work there, and no others.
import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/play/game_setup.dart';

import '../support/app.dart';
import '../support/books.dart';
import '../support/exercises.dart';
import '../support/games.dart';
import '../support/own_puzzles.dart';
import '../support/play.dart';

extension on WidgetTester {
  /// What F1 lists, without what works everywhere.
  Future<List<String>> listKeys({LogicalKeyboardKey key = LogicalKeyboardKey.f1}) async {
    await sendKeyEvent(key, character: key == LogicalKeyboardKey.f1 ? null : '?');
    await pumpAndSettle();
    final dialog = find.byType(AlertDialog);
    expect(find.descendant(of: dialog, matching: find.text('Keyboard shortcuts')), findsWidgets);
    final rows = find.descendant(of: dialog, matching: find.byType(Row));
    final keys = [
      for (final row in widgetList<Row>(rows))
        if (row.children case [
          Expanded(child: Text(data: final label?)),
          _,
          Text(data: final key?),
        ])
          '$key $label',
    ];
    await tapAndSettle(find.text('Close'));
    expect(keys.sublist(keys.length - 2), ['Tab Next button', 'F1 Keyboard shortcuts']);
    return keys.sublist(0, keys.length - 2);
  }
}

void main() {
  const moves = ['← Previous move', '→ Next move', 'Home To the start', 'End To the end'];

  testWidgets('each page lists its keys', variant: windows, (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    for (final path in ['/training', '/games', '/settings', '/play']) {
      await tester.openAt(path);
      expect(await tester.listKeys(), isEmpty, reason: path);
    }

    // In the report the arrows up and down go from mistake to mistake.
    final id = tester.addOperaGame();
    tester.library.setSide(id, Side.black);
    await tester.openAt('/games/$id');
    expect(await tester.listKeys(), [
      ...moves,
      '↑ Previous mistake',
      '↓ Next mistake',
      'F Flip board',
    ]);

    await tester.openAt('/training/openings');
    expect(await tester.listKeys(), [...moves, 'F Flip board']);
    await tester.openAt('/games/insights/plays');
    expect(await tester.listKeys(), [...moves, 'F Flip board']);

    final book = await tester.container().read(bookShelfProvider.notifier).add((
      name: 'Book.pgn',
      bytes: utf8.encode(bookPgn),
    ));
    await tester.openAt('/books/$book/1');
    expect(await tester.listKeys(), [
      ...moves,
      'Page Up Previous game',
      'Page Down Next game',
      'F Flip board',
    ]);
  });

  testWidgets('an exercise goes on with Enter', variant: windows, (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    await tester.addOwnPuzzles(2);
    await tester.openAt('/training/games/own/other/puzzle?id=0');
    expect(await tester.listKeys(), ['L Leave out']);
    await tester.solve();
    expect(await tester.listKeys(), ['Enter Next puzzle', 'L Leave out']);
    // The button says so to those who have a mouse.
    expect(
      find.byWidgetPredicate((it) => it is Tooltip && it.message == 'Next puzzle (Enter)'),
      findsOneWidget,
    );
    final before = tester.exercise;
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(tester.exercise, isNot(same(before)));
    expect(find.text('Hint'), findsOneWidget);
  });

  testWidgets('a game has the moves, and leaves letters to the field', variant: windows, (
    tester,
  ) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    await tester.openAt('/play');
    tester.play.start(
      const GameSetup(
        opponent: MaiaOpponent(1500),
        side: Side.white,
        timeControl: null,
        hasHelp: false,
      ),
      userName: 'You',
    );
    await tester.pumpAndSettle();
    expect(await tester.listKeys(), moves);
  });

  testWidgets('a question mark lists them too', variant: windows, (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    await tester.openAt('/training/openings');
    expect(await tester.listKeys(key: LogicalKeyboardKey.minus), hasLength(5));
    await tester.tapAndSettle(find.byTooltip('Search for an opening'));
    await tester.sendKeyEvent(LogicalKeyboardKey.minus, character: '?');
    await tester.pumpAndSettle();
    expect(find.text('Keyboard shortcuts'), findsNothing);
  });

  testWidgets('End goes to the last move on the pages with openings', variant: windows, (
    tester,
  ) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    await tester.openAt('/training/openings');
    await tester.tapMoves(['e2e4', 'c7c5']);
    await tester.sendKeyEvent(LogicalKeyboardKey.home);
    await tester.pumpAndSettle();
    expect(find.text('Sicilian Defense'), findsNothing);
    await tester.sendKeyEvent(LogicalKeyboardKey.end);
    await tester.pumpAndSettle();
    expect(find.text('Sicilian Defense'), findsOneWidget);
  });
}
