import 'dart:math';
import 'dart:ui';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/saved_board.dart';

import '../../support/app.dart';
import '../../support/chess.dart';

const _file = 'board.json';

final _annotated = readGame(r'''
[White "Åse"]
[Black "Żuk \"the beetle\""]
[Result "1/2-1/2"]

{Before the first move} 1. e4 $1 (1. d4 d5 (1... Nf6 {with "quotes" and a \ in it}) 2. c4) e5 2. Nf3 1/2-1/2
''').game;

/// Plays two moves in such a short time that the second has to wait before it is saved.
void _makeTwoChanges(WidgetTester tester) {
  tester.container().read(boardControllerProvider.notifier)
    ..play(move('e2e4'))
    ..play(move('e7e5'));
  expect(savedTexts[_file], isNot(contains('e5')));
}

void main() {
  group('the text', () {
    test('holds the whole game, where it was open, and who was at the bottom', () {
      final variation = _annotated.forward().nextVariation().forward().nextVariation();
      expect(variation.line, 'd4 Nf6');
      for (final (game, orientation) in [
        (Game(), Side.white),
        (_annotated, Side.black),
        (_annotated.toEnd(), Side.white),
        (variation, Side.white),
        (gameFrom('4k3/8/8/8/8/8/4P3/4K3 b - - 3 40', ['e8d7', 'e2e4']), Side.black),
      ]) {
        final study = orientation == Side.black ? 'a study' : null;
        final board = readBoard(writeBoard((game: game, orientation: orientation, study: study)));
        expect(writePgn(board.game), writePgn(game));
        expect(board.game.line, game.line);
        expect(board.game.path, game.path);
        expect(board.orientation, orientation);
        expect(board.study, study);
      }
    });

    test('is a game or an exception, however damaged', () {
      final text = writeBoard((game: _annotated.toEnd(), orientation: Side.black, study: null));
      final random = Random(1);
      var damaged = 0;
      for (var i = 0; i < 3000; i++) {
        final at = random.nextInt(text.length);
        final broken = switch (i % 3) {
          0 => text.substring(0, at),
          1 => text.replaceRange(at, at + 1, String.fromCharCode(32 + random.nextInt(95))),
          _ => text.replaceRange(at, min(text.length, at + random.nextInt(20)), ''),
        };
        try {
          readBoard(broken);
        } on Exception {
          damaged++;
        }
      }
      expect(damaged, greaterThan(1000));
      for (final other in [
        '',
        'null',
        '[]',
        '{}',
        '{"version": 2, "game": "1. e4", "path": [], "orientation": "white"}',
        '{"version": 1, "game": 7, "path": [], "orientation": "white"}',
        '{"version": 1, "game": "1. e4", "path": {}, "orientation": "white"}',
      ]) {
        expect(() => readBoard(other), throwsFormatException, reason: other);
      }
    });

    test('leads as far along the game as it goes', () {
      SavedBoard read(List<Object?> path) => readBoard(
        '{"version": 1, "game": "1. e4 e5 2. Nf3", "path": $path, "orientation": "white"}',
      );
      expect(read([0, 0]).game.line, 'e4 e5');
      expect(read([0, 0, 0, 0, 0]).game.line, 'e4 e5 Nf3');
      expect(read([0, 1, 0]).game.line, 'e4');
      expect(read([-1]).game.line, '');
    });
  });

  group('the app', () {
    testWidgets('still has the game after it was closed', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['e2e4', 'e7e5', 'g1f3']);
      await tester.tapAndSettle(find.byTooltip('Previous move'));
      await tester.tapMoves(['f2f4']);
      await tester.tapAndSettle(find.byTooltip('Flip board'));

      await tester.startApp();
      expect(tester.currentMove, '2. f4');
      expect(find.text('♞f3'), findsOneWidget);
      expect(tester.orientation, Side.black);
      await tester.tapAndSettle(find.byTooltip('Undo'));
      expect(tester.currentMove, '2. f4', reason: 'the history starts over');

      // Going through the game is worth keeping too.
      await tester.tapAndSettle(find.byTooltip('To the start'));
      await tester.startApp();
      expect(tester.currentMove, isNull);
      await tester.chooseFromMenu('New game');
      await tester.startApp();
      expect(find.text('e4'), findsNothing);
    });

    testWidgets('saves every change at once', (tester) async {
      await tester.startApp();
      expect(savedTexts, isEmpty);
      await tester.tapMoves(['e2e4']);
      expect(savedTexts[_file], contains('1. e4'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tapAndSettle(find.byTooltip('Previous move'));
      expect(savedTexts[_file], contains('"path":[]'));
      await tester.pump(const Duration(seconds: 1));
      await tester.tapAndSettle(find.byTooltip('Flip board'));
      expect(savedTexts[_file], contains('"orientation":"black"'));
    });

    testWidgets('saves the game at once when it goes to the background', (tester) async {
      await tester.startApp();
      _makeTwoChanges(tester);
      addTearDown(() => tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed));
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.idle();
      expect(savedTexts[_file], contains('1. e4 e5'));
    });

    testWidgets('saves the game before its window closes', (tester) async {
      await tester.startApp();
      _makeTwoChanges(tester);
      expect(await tester.binding.handleRequestAppExit(), AppExitResponse.exit);
      expect(savedTexts[_file], contains('1. e4 e5'));
    });

    testWidgets('starts with a new game if the saved one is damaged', (tester) async {
      savedTexts[_file] = '{"version": 1, "game": "1. e4 e5 2. N';
      await tester.startApp();
      expect(tester.takeException(), isFormatException);
      expect(tester.piecesOnBoard, 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR');
      await tester.tapMoves(['d2d4']);
      await tester.startApp();
      expect(tester.currentMove, 'd4');
    });
  });
}
