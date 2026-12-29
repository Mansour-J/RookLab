import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_finder.dart';

import '../support/chess.dart';

const _start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq -';

/// Also a position that the rules do not allow, such as one without a king.
Position _position(String fen) {
  final setup = Setup.parseFen('$fen 0 1');
  // Otherwise a test could rest on a position that cannot be.
  if (setup.board.kings.size == 2) return Chess.fromSetup(setup);
  return Chess(
    board: setup.board,
    turn: setup.turn,
    castles: Castles.fromSetup(setup),
    epSquare: setup.epSquare,
    halfmoves: setup.halfmoves,
    fullmoves: setup.fullmoves,
  );
}

String _sorted(Iterable<String> squares) => ([...squares]..sort()).join(' ');

String _squaresOf(MarkKind kind, String fen) =>
    _sorted({for (final mark in MarkFinder(_position(fen)).find(kind)) mark.square.name});

/// [squares] on the mirrored board, with whatever is said about them.
String _mirrored(String squares) => squares.isEmpty
    ? ''
    : _sorted([
        for (final name in squares.split(' '))
          '${name[0]}${9 - int.parse(name[1])}${name.substring(2)}',
      ]);

/// Every position is checked for both colours. Moves are not counted, because no rule looks at them.
void _expect(MarkKind kind, List<(String, String, String)> positions) => group(kind.name, () {
  for (final (what, fen, squares) in positions) {
    test(what, () {
      expect(_squaresOf(kind, fen), squares);
      final other = swapped('$fen 0 1').split(' ').take(4).join(' ');
      expect(_squaresOf(kind, other), _mirrored(squares), reason: 'with the colours swapped');
    });
  }
});

void main() {
  _expect(MarkKind.undefended, [
    ('what nobody protects', '4k3/8/8/4p3/8/5N2/6P1/4K3 w - -', 'e5'),
    ('whoever is to move', '4k3/8/8/4p3/8/5N2/6P1/4K3 b - -', 'e5'),
    ('not what is protected', '4k3/8/3p4/4p3/8/5N2/6P1/4K3 w - -', ''),
    ('not an even exchange', '4k3/8/3p4/4n3/8/5N2/6P1/4K3 w - -', ''),
    ('what a pawn can take, even if it is protected', '4k3/8/3p4/4n3/3P4/8/8/4K3 w - -', 'e5'),
    ('two rooks against one', '4r1k1/8/8/4r3/8/3B4/4R3/4R1K1 w - -', 'e5'),
    ('a queen in front of a rook does not pay', '3rk3/8/8/3p4/8/8/3Q4/3RK3 w - -', ''),
    ('the king takes what nobody protects', '4k3/8/8/8/8/8/4r3/4K3 w - -', 'e2'),
    ('the king does not take what is protected', '4k3/8/8/8/8/5p2/4r3/4K3 w - -', ''),

    ('a protector pinned to its king', '4k3/1p6/2n5/1B2p3/8/5N2/6P1/4K3 w - -', 'e5'),
    (
      'a protector pinned to its queen',
      // It could take back, but that would cost the queen.
      '3qk3/3b4/5n2/3p2B1/8/2N5/8/4K3 w - -',
      'd5',
    ),
    ('a queen for a queen is no pin', '3qk3/3b4/5n2/3p4/7Q/2N5/8/4K3 w - -', ''),
    ('a pinned piece cannot take', '4k3/4r3/8/8/3p4/8/4N3/4K3 w - -', ''),
    ('a piece pinned to its queen does not take a pawn', '3qk3/8/5n2/6B1/4P3/8/8/4K3 b - -', ''),
    ('but it takes a queen', '3qk3/8/5n2/6B1/6Q1/8/8/4K3 b - -', 'g4'),
    ('taking ends the pin', '3Rb2k/5pr1/5Q2/8/8/8/8/7K w - -', 'e8'),
    ('a protector behind the one who takes', '4k3/8/8/8/8/P1q4R/6P1/6K1 b - -', 'c3'),
    ('the king protects', '4k3/8/8/2b5/8/8/5P2/6K1 b - -', ''),
    ('the king does not protect from two', '5rk1/8/8/2b5/8/8/5P2/6K1 b - -', 'f2'),
    ('a pinned piece still keeps the king away', '4k3/8/8/8/4n2q/8/5P2/4R1K1 w - -', 'f2'),
    (
      'nobody can take back while there is a check from behind',
      '3r2k1/8/8/8/8/2P5/1P1b4/3K4 w - -',
      'c3',
    ),
    ('a pawn becomes a queen where it takes', 'rn2k3/P7/8/8/8/8/8/4K3 w - -', 'a7 b8'),

    ('a pawn that can be taken in passing', '4k3/8/8/8/3Pp3/8/8/4K3 b - d3', 'd4'),
    ('a pawn a move later', '4k3/8/8/8/3Pp3/8/8/4K3 b - -', ''),
    ('a pawn that is taken in passing and avenged', '4k3/8/8/8/3Pp3/8/4K3/8 b - d3', ''),
    ('a pawn that would open a rank to the king', '8/8/8/8/k2Pp2R/8/8/4K3 b - d3', 'e4'),

    ('the other end of a fork with check', 'r3k3/2N5/8/8/8/8/8/4K3 b - -', 'a8'),
    ('whoever is in check cannot take at will', '4k3/8/8/8/1b6/8/n7/R3K3 w - -', ''),
    ('without the check they can', '4k3/8/8/2b5/8/8/n7/R3K3 w - -', 'a2'),
    ('without one king', '8/8/8/4p3/8/5N2/6P1/4K3 w - -', 'e5'),
    ('the start', _start, ''),
  ]);

  _expect(MarkKind.mateThreat, [
    ('on the last rank', '6k1/5ppp/8/8/8/8/8/R5K1 b - -', 'g8'),
    ('not if there is a way out', '6k1/5pp1/7p/8/8/8/8/R5K1 b - -', ''),
    ('not for the side to move, which can just do it', '6k1/5ppp/8/8/8/8/8/R5K1 w - -', ''),
    ('not while there is a check to answer', 'R5k1/5pp1/7p/8/8/8/8/6K1 b - -', ''),
    ('not by a piece that is pinned', '6k1/5ppp/8/8/8/8/5PPP/2r1R1K1 b - -', ''),
    ('by a new queen', '6k1/4Pppp/8/8/8/8/8/6K1 b - -', 'g8'),
    ('by a new knight', '7b/5Ppk/6pp/8/8/1B6/8/6K1 b - -', 'h7'),
    ('without one king', '8/8/8/8/8/8/8/R5K1 b - -', ''),
  ]);

  _expect(MarkKind.discoveredAttack, [
    ('on a queen', '3qk3/8/8/8/3N4/8/8/3RK3 w - -', 'd4'),
    ('whoever is to move', '3qk3/8/8/8/3N4/8/8/3RK3 b - -', 'd4'),
    ('on the king', '4k3/8/8/8/8/4N3/8/4RK2 w - -', 'e3'),
    ('on a piece that nobody protects', '3b2k1/8/8/8/3N4/8/8/3RK3 w - -', 'd4'),
    ('not on one that is protected', '3bk3/8/8/8/3N4/8/8/3RK3 w - -', ''),
    ('not on a pawn', '6k1/3p4/8/8/3N4/8/8/3RK3 w - -', ''),
    ('not through two pieces', '3qk3/8/8/3P4/3N4/8/8/3RK3 w - -', ''),
    ('a pawn opens a diagonal', '6k1/8/8/7q/8/8/4P3/3BK3 w - -', 'e2'),
    ('a pawn does not open its file', '3qk3/8/8/3P4/8/8/8/3RK3 w - -', ''),
    ('unless it can take something', '3qk3/8/4p3/3P4/8/8/8/3RK3 w - -', 'd5'),
    ('a king steps aside', '3qk3/8/8/8/3K4/8/8/R2R4 w - -', 'd4'),
    ('a pinned piece cannot leave', '3q2k1/8/1b6/8/3N4/8/5K2/3RR3 w - -', ''),
    ('a queen that takes the rook first', '3q2k1/8/8/8/3N4/8/8/3R2K1 w - -', ''),
    ('two rooks that look at each other', '3r2k1/8/8/8/3N4/8/8/3RK3 w - -', ''),
    ('a rook in front of a rook attacks by itself', '3qk3/8/8/8/3R4/8/8/3RK3 w - -', ''),
    ('without one king', '3q4/8/8/8/3N4/8/8/3RK3 w - -', 'd4'),
  ]);

  _expect(MarkKind.pin, [
    ('to the king', '4k3/8/2n5/1B6/8/8/8/4K3 w - -', 'c6'),
    ('not through two pieces', '4k3/3p4/2n5/1B6/8/8/8/4K3 w - -', ''),
    ('to a queen', '3qk3/8/5n2/6B1/8/8/8/4K3 w - -', 'f6'),
    ('not to a queen that is protected, by a queen', '3qk3/8/5n2/8/7Q/8/8/4K3 w - -', ''),
    ('to a queen that nobody protects, by a queen', 'k2q4/8/5n2/8/7Q/8/8/4K3 w - -', 'f6'),
    ('to a rook that nobody protects', '3r2k1/8/8/3b4/8/8/8/3R2K1 w - -', 'd5'),
    ('not to a rook that is protected', '3rr1k1/8/8/3b4/8/8/8/3R2K1 w - -', ''),
    ('to a rook that is attacked twice', '3rr1k1/8/8/3b4/8/8/3R4/3R2K1 w - -', 'd5'),
    ('not to something of the same value', '3n2k1/8/8/3b4/8/8/8/3R2K1 w - -', ''),
    ('not a piece that can take what pins it', '3qk3/4b3/8/6B1/8/8/8/4K3 w - -', ''),
    ('unless the king is behind it', '4k3/3b4/8/1B6/8/8/8/4K3 b - -', 'd7'),
    ('not the king in front of a rook', '3rk3/8/8/B7/8/8/8/4K3 w - -', ''),
    ('a pawn on a diagonal', '6k1/5p2/8/8/2B5/8/8/6K1 b - -', 'f7'),
    ('not one that cannot move anyway', '6k1/5p2/5P2/8/2B5/8/8/6K1 b - -', ''),
    ('not a pawn that goes on along its file', '4k3/4p3/8/8/8/8/8/4R1K1 b - -', ''),
    ('unless it could take something', '4k3/4p3/3P4/8/8/8/8/4R1K1 b - -', 'e7'),
    ('or something in passing', '4r1k1/8/8/3pP3/8/8/8/4K3 w - d6', 'e5'),
    ('a rook that can only go along its file', '4r1k1/8/8/8/8/4R3/8/4K3 w - -', 'e3'),
    ('also while there is a check', '4k3/8/2n5/1B6/8/8/4r3/4K3 w - -', 'c6'),
    ('without one king', '8/8/2n5/1B6/8/8/8/4K3 w - -', ''),
  ]);

  _expect(MarkKind.kingInReach, [
    ('of a rook', '4k3/8/8/8/8/8/8/R3K3 w - -', 'e8'),
    ('of the side that is not to move', '4k3/8/8/8/8/8/8/R3K3 b - -', 'e8'),
    ('both kings', 'r3k3/8/8/8/8/8/8/R3K3 w - -', 'e1 e8'),
    ('of a piece behind another', '4k3/8/8/8/8/4N3/8/4RK2 w - -', 'e8'),
    ('of a new queen', '4k3/P7/8/8/8/8/8/4K3 w - -', 'e8'),
    ('not if the check is there already', 'R3k3/8/8/8/8/8/8/4K3 b - -', ''),
    ('a piece that is pinned gives none', '7k/8/8/8/8/8/r2R2K1/8 w - -', 'g2'),
    ('by castling in Chess960', '3k4/8/8/8/8/8/P7/R2K4 w Q -', 'd8'),
    ('not without the right to castle', '3k4/8/8/8/8/8/P7/R2K4 w - -', ''),
    ('without one king', '8/8/8/8/8/8/8/R3K3 w - -', ''),
    ('the start', _start, ''),
  ]);

  _expect(MarkKind.unsupported, [
    ('a piece on its own', '4k3/8/8/8/3N4/8/8/4K3 w - -', 'd4'),
    ('not one that a pawn protects', '4k3/8/8/8/3N4/4P3/8/4K3 w - -', ''),
    ('not a pawn', '4k3/8/8/8/3P4/8/8/4K3 w - -', ''),
    ('a protector that is pinned to its king', '4k3/4r3/8/8/3N4/8/4N3/4K3 w - -', 'd4'),
    ('the king protects', '4k3/8/8/8/8/8/3N4/4K3 w - -', ''),
    ('the king does not protect from two', '3rk3/8/8/8/1b6/8/3N4/4K3 w - -', 'b4 d2'),
    ('two rooks protect each other', '4k3/8/8/8/8/8/8/R2R2K1 w - -', ''),
    ('a protector behind the one who takes', '3R4/3r2k1/8/8/3N4/8/8/6K1 w - -', 'd7 d8'),
    ('rooks that can still castle are at home', '4k3/8/8/8/8/8/8/R3K2R w KQ -', ''),
    ('otherwise they are not', '4k3/8/8/8/8/8/8/R3K2R w - -', 'a1 h1'),
    ('also in Chess960', '4k3/8/8/8/8/8/8/1R1K2R1 w KQ -', ''),
    ('the check does not change it', '4k3/8/8/8/3N4/4P3/8/R3K2r w - -', 'a1 h1'),
    ('without one king', '8/8/8/8/3N4/8/8/4K3 w - -', 'd4'),
  ]);

  _expect(MarkKind.backwardPawn, [
    ('behind the pawns beside it', '4k3/8/3p4/2p1p3/4P3/8/8/4K3 b - -', 'd6'),
    ('not if the square in front is free', '4k3/8/3p4/2p1p3/8/8/8/4K3 b - -', ''),
    ('not if one of them is level', '4k3/8/3pp3/2p5/4P3/8/8/4K3 b - -', ''),
    ('not without pawns beside it', '4k3/8/3p4/8/4P3/8/8/4K3 b - -', ''),
    ('on the edge', '4k3/p7/8/1P6/1p6/8/8/4K3 b - -', 'a7'),
    ('the last of two on the same file', '4k3/8/8/2P1p3/3P4/3P4/8/4K3 w - -', 'd3'),
    ('behind two on the file beside it', '4k3/8/8/8/1p1P4/3P4/2P5/4K3 w - -', 'c2'),
    ('without one king', '8/8/3p4/2p1p3/4P3/8/8/4K3 b - -', 'd6'),
  ]);

  _expect(MarkKind.isolatedPawn, [
    ('with nobody beside it', '4k3/p7/8/8/8/8/P1P5/4K3 w - -', 'a2 a7 c2'),
    ('two on the same file', '4k3/8/8/8/3P4/3P4/8/4K3 w - -', 'd3 d4'),
    ('not on the edge with a neighbour', '4k3/8/8/8/8/8/6PP/4K3 w - -', ''),
    ('not if the neighbour is far away', '4k3/8/1P6/8/8/8/P7/4K3 w - -', ''),
    ('the pawns of the other side do not count', '4k3/8/8/8/3Pp3/8/8/4K3 w - -', 'd4 e4'),
    ('without one king', '8/8/8/8/3P4/8/8/4K3 w - -', 'd4'),
  ]);

  _expect(MarkKind.passedPawn, [
    ('with nothing in its way', '4k3/8/8/3P4/8/8/8/4K3 w - -', 'd5'),
    ('not with a pawn ahead', '4k3/3p4/8/3P4/8/8/8/4K3 w - -', ''),
    ('not with a pawn ahead beside it', '4k3/4p3/8/3P4/8/8/8/4K3 w - -', ''),
    ('two that are level', '4k3/8/8/3Pp3/8/8/8/4K3 w - -', 'd5 e5'),
    ('two that are past each other', '4k3/8/3P4/4p3/8/8/8/4K3 w - -', 'd6 e5'),
    ('not one that can be taken in passing', '4k3/8/8/8/3Pp3/8/8/4K3 b - d3', 'e4'),
    ('two on the same file', '4k3/8/8/3P4/3P4/8/8/4K3 w - -', 'd4 d5'),
    ('on the edge', '4k3/8/8/7P/8/8/8/4K3 w - -', 'h5'),
    ('not on the edge with a pawn ahead', '4k3/8/6p1/7P/8/8/8/4K3 w - -', ''),
    ('a step before the end', '4k3/P7/8/8/8/8/8/4K3 w - -', 'a7'),
    ('without one king', '8/8/8/3P4/8/8/8/4K3 w - -', 'd5'),
  ]);

  _expect(MarkKind.trapped, [
    ('a bishop behind a pawn', '4k3/8/8/8/8/6P1/5P1b/5K2 b - -', 'h2'),
    ('not with a way out', '4k3/8/8/8/8/6P1/5P1b/4K3 b - -', ''),
    ('not if it can take something of its value', '4k3/8/8/8/8/6N1/5P1b/5K2 b - -', ''),
    ('a knight on the edge', '6k1/8/3N4/n2P4/1P6/8/P7/4K3 b - -', 'a5'),
    ('what cannot move at all and is lost', '4k3/8/8/4b3/8/1P6/2P5/N3K3 w - -', 'a1'),
    ('not what cannot move at all and is safe', '4k3/8/8/8/8/1P6/2P5/N3K3 w - -', ''),
    ('nothing while there is a check', '4k3/8/8/8/7r/6P1/5P1b/4RK2 b - -', ''),
    ('without one king', '8/8/8/8/8/6P1/5P1b/5K2 b - -', 'h2'),
    ('the start', _start, ''),
  ]);

  group('mobility', () {
    String counts(String fen) => _sorted([
      for (final mark in MarkFinder(_position(fen)).find(MarkKind.mobility))
        '${mark.square.name}=${mark.count}',
    ]);

    for (final (what, fen, expected) in [
      ('a knight in the corner', '4k3/8/8/8/8/8/8/N3K3 w - -', 'a1=2'),
      ('not where a pawn takes it', '4k3/8/8/8/p7/8/8/N3K3 w - -', 'a1=1'),
      ('an even exchange is no loss', '4k3/8/3p4/4n3/8/3N4/8/4K3 w - -', 'd3=6 e5=8'),
      ('a pinned rook goes along its file', '4r1k1/8/8/8/8/4R3/8/4K3 w - -', 'e3=2 e8=6'),
      ('nothing while there is a check', '4k3/8/8/8/1b6/8/8/R3K3 w - -', ''),
      ('without one king', '8/8/8/8/8/8/8/N3K3 w - -', 'a1=2'),
      (
        'the start',
        _start,
        'a1=0 a8=0 b1=2 b8=2 c1=0 c8=0 d1=0 d8=0 f1=0 f8=0 g1=2 g8=2 h1=0 h8=0',
      ),
    ]) {
      test(what, () {
        expect(counts(fen), expected);
        final other = swapped('$fen 0 1').split(' ').take(4).join(' ');
        expect(counts(other), _mirrored(expected), reason: 'with the colours swapped');
      });
    }
  });

  test('a mark knows the move or the line that it is about', () {
    String lines(MarkKind kind, String fen) => _sorted([
      for (final Mark(:square, :move, :line) in MarkFinder(_position(fen)).find(kind))
        '${square.name}:${move?.uci ?? '${line!.from.name}${line.to.name}'}',
    ]);
    expect(lines(MarkKind.pin, '3qk3/8/5n2/6B1/8/8/8/4K3 w - -'), 'f6:g5d8');
    expect(lines(MarkKind.discoveredAttack, '3qk3/8/8/8/3N4/8/8/3RK3 w - -'), 'd4:d1d8');
    // All of them, because to stop one is not enough.
    expect(lines(MarkKind.mateThreat, '7k/R7/6K1/8/8/8/8/1R6 b - -'), 'h8:a7a8 h8:b1b8');
    // Castling is written as the king taking its rook.
    expect(lines(MarkKind.mateThreat, '4R1R1/8/8/8/8/5k2/8/4K2R b K -'), 'f3:e1h1 f3:h1f1');
  });

  group('together', () {
    String all(String fen, [Set<MarkKind>? kinds]) => [
      for (final mark in marksIn(_position(fen), kinds ?? MarkKind.values.toSet()))
        '${mark.kind.name} ${mark.square.name}',
    ].join(', ');

    test('only what is asked for is marked', () {
      const fen = '4k3/8/2n5/1B6/8/8/P7/4K3 w - -';
      expect(all(fen, {}), '');
      expect(all(fen, {MarkKind.pin}), 'pin c6');
      expect(all(fen, {MarkKind.isolatedPawn, MarkKind.pin}), 'pin c6, isolatedPawn a2');
    });

    test('what says less than another mark on the same square is left out', () {
      const loose = '4k3/8/8/3n4/8/2N5/1P6/4K3 w - -';
      expect(all(loose, {MarkKind.unsupported}), 'unsupported d5');
      expect(all(loose, {MarkKind.unsupported, MarkKind.undefended}), 'undefended d5');

      const mate = '6k1/5ppp/8/8/8/8/8/R5K1 b - -';
      expect(all(mate, {MarkKind.kingInReach}), 'kingInReach g8');
      expect(all(mate, {MarkKind.kingInReach, MarkKind.mateThreat}), 'mateThreat g8');

      const caught = '4k3/8/8/8/8/6P1/5P1b/5K2 b - -';
      expect(all(caught, {MarkKind.mobility}), 'mobility h2');
      expect(all(caught, {MarkKind.mobility, MarkKind.trapped}), 'trapped h2');
    });

    test('nothing is marked when the game is over', () {
      expect(all('R5k1/5ppp/8/8/8/8/8/6K1 b - -'), '');
      expect(all('7k/5Q2/6K1/8/8/8/8/8 b - -'), '');
    });

    test('the best move is not up to the rules', () {
      expect(all('4k3/8/2n5/1B6/8/8/P7/4K3 w - -', {MarkKind.bestMove}), '');
    });

    test('every kind is a threat or a key element', () {
      expect([...MarkKind.threats, ...MarkKind.keyElements], MarkKind.values);
    });
  });
}
