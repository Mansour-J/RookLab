import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/board/move_list.dart';

import '../../support/app.dart';
import '../../support/chess.dart';

const _start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR';

const _opera = '''
[Event "Paris"]
[Date "1858.??.??"]
[White "Morphy"]
[Black "Allies"]
[Result "1-0"]

1. e4 e5 2. Nf3 d6 3. d4 Bg4 1-0
''';

final _loadButton = find.widgetWithText(FilledButton, 'Load');

bool _canLoad(WidgetTester tester) => tester.widget<FilledButton>(_loadButton).enabled;

Future<void> _openDialog(WidgetTester tester) => tester.chooseFromMenu('Load a game or position');

Future<void> _type(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.pumpAndSettle();
}

void main() {
  group('loading', () {
    testWidgets('puts a pasted game on the board, opened at the start', (tester) async {
      final clipboard = FakeClipboard(tester.binding.defaultBinaryMessenger)..text = _opera;
      await tester.startApp(screen: Screens.tabletSideways);
      await tester.tapMoves(['d2d4']);
      await _openDialog(tester);
      expect(clipboard.timesRead, 0, reason: 'only the user decides when to read the clipboard');
      expect(_canLoad(tester), isFalse);

      await tester.tapAndSettle(find.text('Paste'));
      expect(find.text('Morphy – Allies'), findsOneWidget);
      expect(find.text('Paris, 1858, 3 moves'), findsOneWidget);
      await tester.tapAndSettle(_loadButton);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.piecesOnBoard, _start);
      expect(find.text('Bg4'), findsOneWidget);
      expect(find.text('1–0'), findsOneWidget);

      await tester.tapAndSettle(find.byTooltip('Undo'));
      expect(tester.currentMove, 'd4');
    });

    testWidgets('puts a typed position on the board', (tester) async {
      await tester.startApp();
      await _openDialog(tester);
      await _type(tester, '4k3/8/8/8/8/8/4P3/4K3 b - - 0 1');
      expect(find.text('Position'), findsOneWidget);
      expect(find.text('Black to move'), findsNWidgets(1));
      await tester.tapAndSettle(_loadButton);
      expect(tester.piecesOnBoard, '4k3/8/8/8/8/8/4P3/4K3');
      expect(find.text('Black to move'), findsOneWidget);
    });

    testWidgets('is offered where the moves are going to be', (tester) async {
      await tester.startApp();
      await tester.tapAndSettle(find.text('Load a game or position'));
      expect(find.byType(AlertDialog), findsOneWidget);
    });

    testWidgets('can be cancelled', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['d2d4']);
      await _openDialog(tester);
      await _type(tester, _opera);
      await tester.tapAndSettle(find.text('Cancel'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.currentMove, 'd4');
    });

    for (final (text, warning) in [
      (
        '$_opera\n[White "Another"]\n\n1. d4 *\n\n[White "And another"]\n\n1. c4 *',
        'This text has 3 games. Only the first is loaded.',
      ),
      ('1. e4 e5 2. Nf4 Nc6', '2. Nf4 is not a legal move, so the game stops before it.'),
      (
        '1. e4 e5 (1... c5 2. --) 2. Nf3',
        '1 variation has a move that is not legal, and stops before it.',
      ),
      (
        '1. e4 (1. d4 -- 2. c4) e5 (1... c5 2. --) 2. Nf3',
        '2 variations have a move that is not legal, and stop before it.',
      ),
    ]) {
      testWidgets('tells what is left out: $warning', (tester) async {
        await tester.startApp();
        await _openDialog(tester);
        await _type(tester, text);
        expect(find.text(warning), findsOneWidget);
        await tester.tapAndSettle(_loadButton);
        expect(
          find.descendant(of: find.byType(MoveList), matching: find.text('e4')),
          findsOneWidget,
        );
      });
    }

    for (final (text, problem) in [
      ('hello', 'There is no game or position in this text.'),
      ('1. e4 e5 2. Sf3', '“Sf3” is not a move.'),
      ('[Variant "Crazyhouse"]\n\n1. e4 e5', 'Crazyhouse has other rules than chess'),
      ('1. e5 e6', '1. e5 is not a legal move, so there is no game to load.'),
      ('4k3/8/8/8/8/8/8/4K3 w - - 0 1 extra words', 'This is not a complete FEN'),
      ('4k3/8/8/8/8/8/4K3 w - - 0 1', 'does not describe 8 rows of 8 squares'),
      ('4k3/8/8/8/8/8/8/4K3 x - - 0 1', 'who is to move: w or b'),
      ('4k3/8/8/8/8/8/8/4K3 w X - 0 1', 'about castling'),
      ('4k3/8/8/8/8/8/8/4K3 w - z9 0 1', 'about en passant'),
      ('4k3/8/8/8/8/8/8/4K3 w - - x 1', 'end with two numbers'),
      ('8/8/8/8/8/8/8/4K3 w - - 0 1', 'Each side needs exactly one king.'),
      ('4k3/8/8/8/8/8/8/4RK2 w - - 0 1', 'could take the king'),
      ('4k3/8/8/8/8/8/8/P3K3 w - - 0 1', 'There cannot be a pawn'),
    ]) {
      testWidgets('explains what is wrong with "$text"', (tester) async {
        await tester.startApp();
        await _openDialog(tester);
        await _type(tester, text);
        expect(find.textContaining(problem), findsOneWidget);
        expect(_canLoad(tester), isFalse);

        await _type(tester, '');
        expect(find.textContaining(problem), findsNothing);
        expect(_canLoad(tester), isFalse);
      });
    }

    testWidgets('says so if there is nothing to paste', (tester) async {
      final clipboard = FakeClipboard(tester.binding.defaultBinaryMessenger);
      await tester.startApp();
      await _openDialog(tester);
      await tester.tapAndSettle(find.text('Paste'));
      expect(find.text('There is no text on the clipboard.'), findsOneWidget);

      clipboard.isInUse = true;
      await tester.tapAndSettle(find.text('Paste'));
      expect(find.text('There is no text on the clipboard.'), findsOneWidget);
    });

    testWidgets('works without a mouse', variant: desktops, (tester) async {
      final isMac = defaultTargetPlatform == TargetPlatform.macOS;
      final command = isMac ? LogicalKeyboardKey.metaLeft : LogicalKeyboardKey.controlLeft;
      FakeClipboard(tester.binding.defaultBinaryMessenger).text = '1. c4 c5';
      await tester.startApp(screen: Screens.desktop);
      await tester.pressKey(LogicalKeyboardKey.keyO, [command]);
      // Typing goes to the field at once, and not to the board behind it.
      tester.testTextInput.enterText('1. e4 e5');
      await tester.pumpAndSettle();
      await tester.pressKey(LogicalKeyboardKey.enter, [command]);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      expect(tester.currentMove, 'e4');

      await tester.pressKey(LogicalKeyboardKey.keyV, [command]);
      expect(find.text('1 move'), findsOneWidget);
      await tester.pressKey(LogicalKeyboardKey.enter, [command]);
      expect(find.text('c4'), findsOneWidget);

      await tester.pressKey(LogicalKeyboardKey.keyO, [command]);
      await tester.pressKey(LogicalKeyboardKey.enter, [command]);
      expect(find.byType(AlertDialog), findsOneWidget, reason: 'there is nothing to load yet');
      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('c4'), findsOneWidget);
    });
  });

  group('copying', () {
    final game = Game().playAll(['e2e4', 'c7c5', 'g1f3']).back().play(move('b1c3')).back();

    testWidgets('puts the whole game on the clipboard', (tester) async {
      final clipboard = FakeClipboard(tester.binding.defaultBinaryMessenger);
      await tester.startApp();
      await tester.show(game);
      await tester.chooseFromMenu('Copy the game (PGN)');
      expect(clipboard.text, writePgn(game));
      expect(clipboard.text, contains('1. e4 c5 2. Nf3 ( 2. Nc3 ) *'));
      expect(find.text('The game was copied'), findsOneWidget);
    });

    testWidgets('puts the current position on the clipboard', (tester) async {
      final clipboard = FakeClipboard(tester.binding.defaultBinaryMessenger);
      await tester.startApp();
      await tester.show(game);
      await tester.chooseFromMenu('Copy the position (FEN)');
      expect(clipboard.text, 'rnbqkbnr/pp1ppppp/8/2p5/4P3/8/PPPP1PPP/RNBQKBNR w KQkq - 0 2');
      expect(find.text('The position was copied'), findsOneWidget);
    });

    testWidgets('says so if it does not work', (tester) async {
      FakeClipboard(tester.binding.defaultBinaryMessenger).isInUse = true;
      await tester.startApp();
      await tester.chooseFromMenu('Copy the game (PGN)');
      expect(find.textContaining('Copying did not work'), findsOneWidget);
    });

    testWidgets('works with the keyboard', (tester) async {
      final clipboard = FakeClipboard(tester.binding.defaultBinaryMessenger);
      await tester.startApp();
      await tester.show(game);
      await tester.pressKey(LogicalKeyboardKey.keyC, [LogicalKeyboardKey.controlLeft]);
      expect(clipboard.text, writePgn(game));
      await tester.pressKey(LogicalKeyboardKey.keyC, [
        LogicalKeyboardKey.controlLeft,
        LogicalKeyboardKey.shiftLeft,
      ]);
      expect(clipboard.text, game.position.fen);
    });
  });
}
