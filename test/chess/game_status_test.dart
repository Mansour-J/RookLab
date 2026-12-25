import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';

import '../support/chess.dart';

Matcher isOver(GameEnding ending, {Side? winner}) => isA<GameOver>()
    .having((status) => status.ending, 'ending', ending)
    .having((status) => status.winner, 'winner', winner);

Matcher isOngoing({Set<DrawClaim> claims = const {}}) =>
    isA<GameOngoing>().having((status) => status.drawClaims, 'drawClaims', claims);

void main() {
  test('a new game is ongoing, with White to move', () {
    final status = Game().status;
    expect(status, isOngoing());
    expect((status as GameOngoing).turn, Side.white);
    expect(status.isCheck, isFalse);
  });

  group('checkmate', () {
    test('is won by the side that gave it', () {
      final foolsMate = Game().playAll(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
      expect(foolsMate.moves.last.san, 'Qh4#');
      expect(foolsMate.status, isOver(GameEnding.checkmate, winner: Side.black));

      final backRank = gameFrom('6k1/5ppp/8/8/8/8/8/R3K3 w - - 0 1', ['a1a8']);
      expect(backRank.status, isOver(GameEnding.checkmate, winner: Side.white));
    });

    test('is not declared while the check can be answered', () {
      for (final (answer, fen) in [
        ('taking the rook', '6k1/1b3ppp/8/8/8/8/8/R3K3 w - - 0 1'),
        ('blocking with the knight', '6k1/4nppp/8/8/8/8/8/R3K3 w - - 0 1'),
        ('stepping out of the back rank', '6k1/5pp1/8/8/8/8/8/R3K3 w - - 0 1'),
      ]) {
        final status = gameFrom(fen, ['a1a8']).status;
        expect(status, isOngoing(), reason: answer);
        expect((status as GameOngoing).isCheck, isTrue, reason: answer);
      }
    });
  });

  test('stalemate is a draw', () {
    final game = gameFrom('7k/8/6K1/8/8/8/8/5Q2 w - - 0 1', ['f1f7']);
    expect(game.status, isOver(GameEnding.stalemate));
  });

  group('insufficient material', () {
    const drawn = {
      'king against king': '4k3/8/8/8/8/8/8/4K3 w - - 0 1',
      'king and bishop against king': '4k3/8/8/8/8/8/8/2B1K3 w - - 0 1',
      'king and knight against king': '4k3/8/8/8/8/8/8/1N2K3 w - - 0 1',
      'bishops on the same colour': '4kb2/8/8/8/8/8/8/2B1K3 w - - 0 1',
    };
    const playable = {
      'bishops on opposite colours': '2b1k3/8/8/8/8/8/8/2B1K3 w - - 0 1',
      'two knights against king': '4k3/8/8/8/8/8/8/1N2K1N1 w - - 0 1',
      'knight against knight': '4k1n1/8/8/8/8/8/8/1N2K3 w - - 0 1',
      'a single pawn': '4k3/8/8/8/8/8/4P3/4K3 w - - 0 1',
      'a single rook': '4k3/8/8/8/8/8/8/R3K3 w - - 0 1',
    };

    drawn.forEach((name, fen) {
      test('ends the game: $name', () {
        expect(gameFrom(fen).status, isOver(GameEnding.insufficientMaterial));
      });
    });
    playable.forEach((name, fen) {
      test('does not end the game: $name', () => expect(gameFrom(fen).status, isOngoing()));
    });

    test('is noticed when the last mating piece is captured', () {
      final game = gameFrom('4k3/8/8/8/8/8/3r4/4K3 w - - 0 1', ['e1d2']);
      expect(game.status, isOver(GameEnding.insufficientMaterial));
    });
  });

  group('repetition', () {
    // Both knights out and back again: the position before it recurs.
    const shuffle = ['g1f3', 'g8f6', 'f3g1', 'f6g8'];

    test('can be claimed the third time and ends the game the fifth time', () {
      var game = Game();
      expect(game.status, isOngoing(), reason: 'first occurrence');
      game = game.playAll(shuffle);
      expect(game.status, isOngoing(), reason: 'second occurrence');
      game = game.playAll(shuffle);
      expect(game.status, isOngoing(claims: {DrawClaim.threefoldRepetition}));
      game = game.playAll(shuffle);
      expect(game.status, isOngoing(claims: {DrawClaim.threefoldRepetition}));
      game = game.playAll(shuffle);
      expect(game.status, isOver(GameEnding.fivefoldRepetition));
    });

    test('can no longer be claimed once the position has changed', () {
      final game = Game().playAll([...shuffle, ...shuffle, 'e2e4']);
      expect(game.status, isOngoing());
    });

    test('does not have to be consecutive', () {
      final game = Game().playAll([
        ...shuffle,
        ...['b1c3', 'g8f6', 'c3b1', 'f6g8'],
      ]);
      expect(game.status, isOngoing(claims: {DrawClaim.threefoldRepetition}));
    });

    test('does not count positions with different castling rights', () {
      // After the first king move White can no longer castle, so the starting position never recurs.
      const fen = '4k2r/8/8/8/8/8/8/4K2R w K - 0 1';
      const kings = ['e1e2', 'e8e7', 'e2e1', 'e7e8'];
      final twice = gameFrom(fen, [...kings, ...kings]);
      expect(twice.position.board, twice.start.position.board);
      expect(twice.status, isOngoing());
      expect(twice.playAll(kings).status, isOngoing(claims: {DrawClaim.threefoldRepetition}));
    });

    test('does not count a position where en passant was possible', () {
      const rooks = ['h1h2', 'h8h7', 'h2h1', 'h7h8'];
      final possible = gameFrom('4k2r/3p4/8/4P3/8/8/8/4K2R b - - 0 1', ['d7d5']);
      expect(possible.playAll([...rooks, ...rooks]).status, isOngoing());

      // With no white pawn next to it, the same double step changes nothing.
      final impossible = gameFrom('4k2r/3p4/8/6P1/8/8/8/4K2R b - - 0 1', ['d7d5']);
      expect(
        impossible.playAll([...rooks, ...rooks]).status,
        isOngoing(claims: {DrawClaim.threefoldRepetition}),
      );
    });

    test('does not count a position with the other side to move', () {
      // White loses a move with the king, so the same placement arises with Black to move.
      final game = gameFrom('4k3/8/8/8/8/8/8/R3K3 w - - 0 1', [
        ...['e1d2', 'e8e7', 'd2e2', 'e7e8', 'e2e1'],
        ...['e8e7', 'e1d2', 'e7e8', 'd2e2', 'e8e7', 'e2e1', 'e7e8'],
      ]);
      expect(game.position.board, game.start.position.board);
      expect(game.status, isOngoing());
    });
  });

  group('move-count rules', () {
    String quiet(int halfmoves) => '4k3/8/8/8/8/8/8/R3K3 w - - $halfmoves 90';

    test('50 moves by each side can be claimed', () {
      expect(gameFrom(quiet(98), ['a1a2']).status, isOngoing());
      expect(gameFrom(quiet(99), ['a1a2']).status, isOngoing(claims: {DrawClaim.fiftyMoveRule}));
    });

    test('75 moves by each side end the game', () {
      expect(gameFrom(quiet(148), ['a1a2']).status, isOngoing(claims: {DrawClaim.fiftyMoveRule}));
      expect(gameFrom(quiet(149), ['a1a2']).status, isOver(GameEnding.seventyFiveMoveRule));
    });

    test('a pawn move or a capture starts the count again', () {
      const pawn = '4k3/8/8/8/8/8/4P3/R3K3 w - - 149 90';
      expect(gameFrom(pawn, ['e2e4']).status, isOngoing());
      const capture = '4k3/8/8/8/8/8/r7/R3K3 w - - 149 90';
      expect(gameFrom(capture, ['a1a2']).status, isOngoing());
    });

    test('checkmate on the last move of the count still wins', () {
      final game = gameFrom('6k1/5ppp/8/8/8/8/8/R3K3 w - - 149 90', ['a1a8']);
      expect(game.status, isOver(GameEnding.checkmate, winner: Side.white));
    });
  });
}
