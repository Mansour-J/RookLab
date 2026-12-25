import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';

import '../support/chess.dart';

/// `1. e4 e5 2. Nf3 Nc6 3. Bb5`, in which `2. f4`, `2… Nf6` and `3. Bc4 Bc5 4. O-O` were tried too,
/// and `3. Nc3` in answer to `2… Nf6`.
Game _withVariations() {
  final knights = Game().playAll(['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5']);
  final gambit = knights.toStart().forward().forward().play(move('f2f4'));
  final petrov = gambit.toStart().forward().forward().forward().playAll(['g8f6', 'b1c3']);
  final italian = petrov.toStart().forward().forward().forward().forward();
  return italian.playAll(['f1c4', 'f8c5', 'e1g1']);
}

Iterable<GameNode> _allNodes(GameNode node) sync* {
  yield node;
  for (final child in node.children) {
    yield* _allNodes(child);
  }
}

void main() {
  group('playing a move', () {
    test('adds it to the end of the line', () {
      final game = Game().playAll(['e2e4', 'e7e5']);
      expect(game.tree, 'e4 e5');
      expect(game.line, 'e4 e5');
      expect(game.isAtEnd, isTrue);
    });

    test('adds a variation if there was another move already', () {
      final game = Game().playAll(['e2e4', 'e7e5']).back().play(move('c7c5'));
      expect(game.tree, 'e4 e5 (c5)');
      expect(game.line, 'e4 c5');
      expect(game.play(move('g1f3')).tree, 'e4 e5 (c5 Nf3)');
    });

    test('only goes there if it was played before', () {
      final game = _withVariations().toStart();
      for (final (moves, line) in [
        (['e2e4', 'e7e5', 'g1f3'], 'e4 e5 Nf3'),
        (['e2e4', 'e7e5', 'f2f4'], 'e4 e5 f4'),
        (['e2e4', 'e7e5', 'g1f3', 'g8f6', 'b1c3'], 'e4 e5 Nf3 Nf6 Nc3'),
      ]) {
        final replayed = game.playAll(moves);
        expect(replayed.line, line);
        expect(replayed.start, same(game.start));
      }
    });

    test('knows castling by either way to make it', () {
      final game = gameFrom('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1', ['e1g1']);
      expect(game.back().play(move('e1h1')).start, same(game.start));
      final other = gameFrom('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1', ['e1a1']);
      expect(other.back().play(move('e1c1')).start, same(other.start));
    });

    test('leaves the game it is played in as it was', () {
      final before = _withVariations();
      final (tree, line) = (before.tree, before.line);
      before.play(move('g8f6'));
      before.toStart().play(move('d2d4'));
      before.delete();
      before.makeMainLine();
      expect(before.tree, tree);
      expect(before.line, line);
    });
  });

  test('variations are kept where they belong', () {
    final game = _withVariations();
    expect(game.tree, 'e4 e5 Nf3 (f4) Nc6 (Nf6 Nc3) Bb5 (Bc4 Bc5 O-O)');
    expect(game.line, 'e4 e5 Nf3 Nc6 Bc4 Bc5 O-O');
  });

  group('going', () {
    test('back and forward moves one step along the current line', () {
      var game = _withVariations();
      game = game.back();
      expect(game.line, 'e4 e5 Nf3 Nc6 Bc4 Bc5');
      game = game.back().back();
      expect(game.line, 'e4 e5 Nf3 Nc6');
      expect(game.forward().line, 'e4 e5 Nf3 Nc6 Bb5', reason: 'the main line comes first');
    });

    test('to the start and to the end', () {
      final game = _withVariations();
      expect(game.toStart().line, '');
      expect(game.toStart().toEnd().line, 'e4 e5 Nf3 Nc6 Bb5');
      expect(game.back().back().toEnd().line, 'e4 e5 Nf3 Nc6 Bc4 Bc5 O-O');
    });

    test('past the start or the end stays there', () {
      final game = _withVariations();
      expect(game.isAtEnd, isTrue);
      expect(game.forward(), same(game));
      final start = game.toStart();
      expect(start.isAtStart, isTrue);
      expect(start.back(), same(start));
      expect(start.position, Chess.initial);
    });

    test('to any move opens the game there, by the moves that lead to it', () {
      final game = _withVariations();
      final nodes = _allNodes(game.start).toList();
      expect(nodes, hasLength(12));
      for (final node in nodes) {
        final opened = game.goTo(node);
        expect(opened.current, same(node));
        expect(opened.start, same(game.start));
        expect(Game().playAll(opened.moves.map((m) => m.move.uci)).position, node.position);
      }
    });

    test('to a move that is not in the game is an error', () {
      final other = Game().play(move('e2e4'));
      expect(() => _withVariations().goTo(other.current), throwsArgumentError);
    });
  });

  group('going to another variation', () {
    final game = readGame('1. e4 e5 (1... c5 2. Nf3) (1... e6)').game;

    test('changes the last move to one that was tried instead', () {
      final [_, e5] = game.toEnd().moves;
      final atE5 = game.goTo(e5);
      expect(atE5.nextVariation().line, 'e4 c5');
      expect(atE5.nextVariation().nextVariation().line, 'e4 e6');
      expect(atE5.nextVariation().nextVariation().previousVariation().line, 'e4 c5');
    });

    test('stays where it is if there are no more', () {
      final atE5 = game.toEnd();
      expect(atE5.previousVariation(), same(atE5));
      final atE6 = atE5.nextVariation().nextVariation();
      expect(atE6.nextVariation(), same(atE6));
      expect(game.nextVariation(), same(game));
      expect(game.forward().nextVariation().line, 'e4');
    });
  });

  group('deleting', () {
    test('removes a move and all that followed it', () {
      final game = _withVariations().back().back();
      expect(game.line, 'e4 e5 Nf3 Nc6 Bc4');
      final shorter = game.delete();
      expect(shorter.line, 'e4 e5 Nf3 Nc6');
      expect(shorter.tree, 'e4 e5 Nf3 (f4) Nc6 (Nf6 Nc3) Bb5');
    });

    test('puts the first variation in the place of the main line', () {
      final game = _withVariations().toStart().forward().forward().forward().delete();
      expect(game.line, 'e4 e5');
      expect(game.tree, 'e4 e5 f4');
    });

    test('has nothing to remove at the start', () {
      final start = _withVariations().toStart();
      expect(start.delete(), same(start));
    });
  });

  group('the main line', () {
    test('is told apart from variations', () {
      final game = _withVariations();
      expect(game.isMainLine, isFalse);
      expect(game.back().back().isMainLine, isFalse);
      expect(game.back().back().back().isMainLine, isTrue);
      expect(game.toStart().isMainLine, isTrue);
      expect(game.toStart().toEnd().isMainLine, isTrue);
    });

    test('can be replaced by a variation, also by one within another', () {
      final game = _withVariations().makeMainLine();
      expect(game.tree, 'e4 e5 Nf3 (f4) Nc6 (Nf6 Nc3) Bc4 (Bb5) Bc5 O-O');
      expect(game.line, 'e4 e5 Nf3 Nc6 Bc4 Bc5 O-O', reason: 'still opened at the same position');
      expect(game.isMainLine, isTrue);

      // First a variation on the variation 2. f4, and then that one becomes the main line.
      final accepted = game.toStart().playAll(['e2e4', 'e7e5', 'f2f4', 'e5f4']);
      final declined = accepted.back().play(move('f8c5'));
      expect(
        declined.makeMainLine().tree,
        'e4 e5 f4 (Nf3 Nc6 (Nf6 Nc3) Bc4 (Bb5) Bc5 O-O) Bc5 (exf4)',
      );
    });

    test('that is the main line already stays as it is', () {
      final game = _withVariations().toStart().toEnd();
      expect(game.makeMainLine().start, same(game.start));
    });
  });

  test('a change shares everything it does not touch', () {
    final before = _withVariations();
    final after = before.toStart().forward().play(move('c7c5'));
    final [untouched, _] = after.start.children.single.children;
    expect(untouched, same(before.start.children.single.children.single));
  });

  group('a move', () {
    test('is numbered as it is written', () {
      final game = Game().playAll(['e2e4', 'e7e5', 'g1f3']);
      expect(game.moves.map((m) => m.numbered), ['1. e4', '1… e5', '2. Nf3']);
      final later = gameFrom('4k3/8/8/8/8/8/4P3/4K3 b - - 3 41', ['e8d7', 'e2e4']);
      expect(later.moves.map((m) => m.numbered), ['41… Kd7', '42. e4']);
      expect(later.moves.map((m) => (m.side, m.number)), [(Side.black, 41), (Side.white, 42)]);
    });

    test('is shown on the squares where the king really is when it castles', () {
      const ready = 'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1';
      expect(gameFrom(ready, ['e1h1']).moves.last.onBoard, move('e1g1'));
      expect(gameFrom(ready, ['e1a1', 'e8g8']).moves.map((m) => m.onBoard), [
        move('e1c1'),
        move('e8g8'),
      ]);
      expect(gameFrom(ready, ['e1e2']).moves.last.onBoard, move('e1e2'));
      // Chess960: the king is on b1 and castles with the rook on c1.
      final chess960 = gameFrom('4k3/8/8/8/8/8/8/1KR5 w C - 0 1', ['b1c1']);
      expect(chess960.moves.last.san, 'O-O');
      expect(chess960.moves.last.onBoard, move('b1g1'));
    });
  });

  group('the result', () {
    test('is what the board says at the end of the main line', () {
      expect(Game().result, '*');
      final mate = Game().playAll(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
      expect(mate.result, '0-1');
      expect(mate.toStart().result, '0-1', reason: 'wherever the game is opened');
      expect(gameFrom('7k/8/6K1/8/8/8/8/5Q2 w - - 0 1', ['f1f7']).result, '1/2-1/2');
      final inVariation = Game().playAll(['f2f3', 'e7e5', 'g2g4', 'a7a6']).back();
      expect(inVariation.play(move('d8h4')).result, '*', reason: 'the mate is in a variation');
    });

    test('is what the tags say if the board does not show it', () {
      final start = Game().playAll(['e2e4']).start;
      expect(Game.from(start, tags: {'Result': '1-0'}).result, '1-0');
      expect(Game.from(start, tags: {'Result': 'unknown'}).result, '*');
      final mate = Game().playAll(['f2f3', 'e7e5', 'g2g4', 'd8h4']).start;
      expect(Game.from(mate, tags: {'Result': '1-0'}).result, '0-1');
    });
  });

  test('a game of a thousand moves is no problem', () {
    final game = Game().playAll([for (var i = 0; i < 500; i++) ...knightsOutAndBack]);
    expect(game.moves, hasLength(2000));
    final first = game.toStart().play(move('e2e4'));
    expect(first.goTo(game.moves.last).moves, hasLength(2000));
    expect(first.goTo(game.moves.last).makeMainLine().start, same(first.start));
  });
}
