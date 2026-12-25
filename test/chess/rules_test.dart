// Checks the rules of chess as RookLab applies them: dartchess's move generation through
// [GameLine], at the version we ship. If a dartchess upgrade changes a rule, this fails.
import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_line.dart';
import 'package:rooklab/chess/game_status.dart';

import '../support/chess.dart';

void main() {
  group('move generation', () {
    // Published node counts, see https://www.chessprogramming.org/Perft_Results. Matching them means
    // that every legal move, and no illegal one, was generated.
    const cases = [
      ('initial position', 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1', 4, 197281),
      (
        'castling, pins and promotions',
        'r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1',
        3,
        97862,
      ),
      ('en passant discovering check', '8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1', 4, 43238),
      (
        'promotion with check',
        'r3k2r/Pppp1ppp/1b3nbN/nP6/BBP1P3/q4N2/Pp1P2PP/R2Q1RK1 w kq - 0 1',
        3,
        9467,
      ),
      (
        'capturing a castling rook',
        'rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8',
        3,
        62379,
      ),
      ('Chess960', 'bqnb1rkr/pp3ppp/3ppn2/2p5/5P2/P2P4/NPP1P1PP/BQ1BNRKR w HFhf - 2 9', 3, 12189),
    ];

    for (final (name, fen, depth, nodes) in cases) {
      test('$name: $nodes positions at depth $depth', () {
        expect(perft(positionFrom(fen), depth), nodes);
      });
    }
  });

  group('castling', () {
    const ready = 'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1';

    test('moves the king and the rook, to either side', () {
      expect(lineFrom(ready, ['e1g1']).position.board.fen, 'r3k2r/8/8/8/8/8/8/R4RK1');
      expect(lineFrom(ready, ['e1c1']).position.board.fen, 'r3k2r/8/8/8/8/8/8/2KR3R');
      expect(lineFrom(ready, ['e1g1', 'e8c8']).moves.map((m) => m.san), ['O-O', 'O-O-O']);
    });

    test('is illegal after the king or the rook has moved, even if it moved back', () {
      expect(() => lineFrom(ready, ['e1e2', 'a8b8', 'e2e1', 'b8a8', 'e1g1']), throwsIllegal);
      final rookMoved = lineFrom(ready, ['h1h2', 'a8b8', 'h2h1', 'b8a8']);
      expect(() => rookMoved.play(move('e1g1')), throwsIllegal);
      expect(rookMoved.play(move('e1c1')).moves.last.san, 'O-O-O');
    });

    test('is illegal out of, through and into check', () {
      expect(() => lineFrom('4k3/8/8/8/8/8/4r3/4K2R w K - 0 1', ['e1g1']), throwsIllegal);
      expect(() => lineFrom('4kr2/8/8/8/8/8/8/4K2R w K - 0 1', ['e1g1']), throwsIllegal);
      expect(() => lineFrom('4k1r1/8/8/8/8/8/8/4K2R w K - 0 1', ['e1g1']), throwsIllegal);
    });

    test('is legal when only the rook is attacked or passes an attacked square', () {
      expect(lineFrom('1r2k3/8/8/8/8/8/8/R3K3 w Q - 0 1', ['e1c1']).moves.last.san, 'O-O-O');
      expect(lineFrom('r3k3/8/8/8/8/8/8/R3K3 w Q - 0 1', ['e1c1']).moves.last.san, 'O-O-O');
    });

    test('is illegal while a piece stands in between', () {
      expect(() => lineFrom('4k3/8/8/8/8/8/8/RN2K3 w Q - 0 1', ['e1c1']), throwsIllegal);
    });
  });

  group('en passant', () {
    test('captures the pawn that just passed', () {
      final line = GameLine().playAll(['e2e4', 'a7a6', 'e4e5', 'd7d5', 'e5d6']);
      expect(line.moves.last.san, 'exd6');
      expect(line.position.board.pieceAt(Square.d5), isNull);
    });

    test('is only possible on the very next move', () {
      final late = GameLine().playAll(['e2e4', 'a7a6', 'e4e5', 'd7d5', 'g1f3', 'a6a5']);
      expect(() => late.play(move('e5d6')), throwsIllegal);
    });

    test('is illegal when it would expose the king', () {
      // Both pawns leave the fifth rank, opening it for the rook.
      expect(() => lineFrom('4k3/8/8/K2pP2r/8/8/8/8 w - d6 0 1', ['e5d6']), throwsIllegal);
    });
  });

  group('promotion', () {
    const ready = '1n2k3/P7/8/8/8/8/8/4K3 w - - 0 1';

    test('is possible to a queen, rook, bishop or knight', () {
      for (final (uci, san) in [
        ('a7a8q', 'a8=Q'),
        ('a7a8r', 'a8=R'),
        ('a7a8b', 'a8=B'),
        ('a7b8n', 'axb8=N'),
      ]) {
        expect(lineFrom(ready, [uci]).moves.last.san, san);
      }
    });

    test('is impossible to a king or a pawn, or for another piece', () {
      expect(() => lineFrom(ready, ['a7a8k']), throwsIllegal);
      expect(() => lineFrom(ready, ['a7a8p']), throwsIllegal);
      expect(() => lineFrom('4k3/R7/8/8/8/8/8/4K3 w - - 0 1', ['a7a8q']), throwsIllegal);
    });

    test('must name the piece', () {
      expect(() => lineFrom(ready, ['a7a8']), throwsIllegal);
      expect(() => lineFrom('4k3/8/8/8/8/8/p7/4K3 b - - 0 1', ['a2a1']), throwsIllegal);
    });
  });

  group('check', () {
    test('must be answered', () {
      final line = GameLine().playAll(['e2e4', 'f7f6', 'd1h5']);
      expect(line.status, isA<GameOngoing>().having((s) => s.isCheck, 'isCheck', isTrue));
      expect(() => line.play(move('a7a6')), throwsIllegal);
      expect(line.play(move('g7g6')).status, isA<GameOngoing>());
    });

    test('from two pieces can only be answered by moving the king', () {
      // The queen could take the rook, but the knight is giving check too.
      const fen = '4k3/8/5N2/8/8/8/8/K3R2q b - - 0 1';
      expect(() => lineFrom(fen, ['h1e1']), throwsIllegal);
      expect(lineFrom(fen, ['e8f7']).moves.last.san, 'Kf7');
    });

    test('may not be exposed by moving a pinned piece', () {
      expect(() => lineFrom('4r1k1/8/8/8/8/8/4N3/4K3 w - - 0 1', ['e2c3']), throwsIllegal);
    });
  });

  test('a player cannot move out of turn or move the other side', () {
    expect(() => GameLine().play(move('e7e5')), throwsIllegal);
    expect(() => GameLine().playAll(['e2e4', 'd2d4']), throwsIllegal);
  });
}
