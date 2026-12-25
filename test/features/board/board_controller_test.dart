import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/saved_board.dart';
import 'package:rooklab/storage/saved_text.dart';

import '../../support/chess.dart';

void main() {
  late ProviderContainer container;
  late BoardController board;
  BoardState state() => container.read(boardControllerProvider);
  void play(List<String> uciMoves) => uciMoves.map(move).forEach(board.play);

  setUp(() {
    container = ProviderContainer.test(
      overrides: [savedBoardProvider.overrideWithValue(SavedText(write: (_) async {}))],
    );
    board = container.read(boardControllerProvider.notifier);
  });

  test('starts with a new game, and nothing to undo', () {
    expect(state().isNewGame, isTrue);
    expect(state().earlier, isEmpty);
    expect(state().later, isEmpty);
    board
      ..undo()
      ..redo()
      ..back()
      ..forward()
      ..delete()
      ..makeMainLine()
      ..newGame();
    expect(state().isNewGame, isTrue);
    expect(state().earlier, isEmpty);
  });

  group('undo and redo', () {
    test('take back moves and play them again', () {
      play(['e2e4', 'e7e5', 'g1f3']);
      board
        ..undo()
        ..undo();
      expect(state().game.tree, 'e4');
      board.redo();
      expect(state().game.tree, 'e4 e5');
      expect(state().game.line, 'e4 e5');
      board.redo();
      expect(state().game.tree, 'e4 e5 Nf3');
      expect(state().later, isEmpty);
    });

    test('skip stepping through the game, which changes nothing', () {
      play(['e2e4', 'e7e5']);
      board
        ..toStart()
        ..forward()
        ..forward()
        ..back()
        ..undo();
      expect(state().game.tree, 'e4');
      expect(state().game.line, 'e4');
    });

    test('skip moves that were there already', () {
      play(['e2e4', 'e7e5']);
      board.toStart();
      play(['e2e4']);
      expect(state().game.tree, 'e4 e5');
      expect(state().earlier, hasLength(2));
    });

    test('bring back what was deleted, and the place in the game', () {
      play(['e2e4', 'e7e5', 'g1f3']);
      board
        ..back()
        ..delete();
      expect(state().game.tree, 'e4');
      board.undo();
      expect(state().game.tree, 'e4 e5 Nf3');
      expect(state().game.line, 'e4 e5');
      board.redo();
      expect(state().game.tree, 'e4');
    });

    test('restore the order of the variations', () {
      play(['e2e4']);
      board.back();
      play(['d2d4']);
      board.makeMainLine();
      expect(state().game.tree, 'd4 (e4)');
      board.undo();
      expect(state().game.tree, 'e4 (d4)');
    });

    test('return to the game before a new one', () {
      play(['e2e4', 'c7c5']);
      board.newGame();
      expect(state().isNewGame, isTrue);
      board.undo();
      expect(state().game.line, 'e4 c5');

      board.load(gameFrom('4k3/8/8/8/8/8/8/4K2R w K - 0 1'));
      expect(state().game.position.board.pieceAt(Square.h1), Piece.whiteRook);
      board.undo();
      expect(state().game.line, 'e4 c5');
    });

    test('cannot redo what no longer follows', () {
      play(['e2e4']);
      board.undo();
      play(['d2d4']);
      expect(state().later, isEmpty);
      board.redo();
      expect(state().game.tree, 'd4');
    });

    test('leave the board the way it was turned', () {
      play(['e2e4']);
      board
        ..flip()
        ..undo();
      expect(state().orientation, Side.black);
      board.newGame();
      expect(state().orientation, Side.black);
    });

    test('go back 200 changes at most', () {
      play([for (var i = 0; i < 63; i++) ...knightsOutAndBack]);
      expect(state().game.moves, hasLength(252));
      while (state().earlier.isNotEmpty) {
        board.undo();
      }
      expect(state().game.moves, hasLength(52));
      while (state().later.isNotEmpty) {
        board.redo();
      }
      expect(state().game.moves, hasLength(252));
    });
  });

  test('there is something to clear unless the board shows an untouched starting position', () {
    for (final game in [
      Game().playAll(['e2e4']).back(),
      gameFrom('4k3/8/8/8/8/8/8/4K2R w K - 0 1'),
      readGame('[White "Paul Morphy"]\n\n*').game,
      readGame('[Event "?"]\n\n{A game to come} *').game,
    ]) {
      board.load(game);
      expect(state().isNewGame, isFalse, reason: writePgn(game));
      board.newGame();
      expect(state().isNewGame, isTrue);
    }
  });
}
