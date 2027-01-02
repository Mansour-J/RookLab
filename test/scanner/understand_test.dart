import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/scanner/network.dart';
import 'package:rooklab/scanner/understand.dart';

const _kinds = '.PNBRQKpnbrqk';

/// What the network would say about these pieces, from the top left. There are seven between what it is sure of and
/// everything else, and two if it could also be what is in [orElse].
BoardScores _scores(String pieces, {Map<int, String> orElse = const {}}) {
  final squares = Float32List(64 * 14);
  for (final (place, piece) in pieces.replaceAll(' ', '').split('').indexed) {
    squares[place * 14 + _kinds.indexOf(piece)] = 7;
  }
  for (final MapEntry(key: place, value: piece) in orElse.entries) {
    squares[place * 14 + _kinds.indexOf(piece)] = 5;
  }
  return (squares: squares, board: Float32List(6));
}

String _read(List<({Object? piece, double certainty})> squares) =>
    [for (final (:piece, certainty: _) in squares) piece == null ? '.' : _letter('$piece')]
        .join()
        .replaceAllMapped(RegExp('.{8}'), (it) => '${it[0]} ')
        .trim();

/// The letter of a piece, as in a FEN. dartchess calls it "whiteKnight", for example.
String _letter(String name) {
  final role = name.replaceFirst(RegExp('^(white|black)'), '').toLowerCase();
  final letter = role == 'knight' ? 'n' : role[0];
  return name.startsWith('white') ? letter.toUpperCase() : letter;
}

void main() {
  const rest = '....k... ........ ........ ........ ........ ........ ........ ....K...';
  String withPieces(Map<int, String> pieces) {
    final squares = rest.replaceAll(' ', '').split('');
    pieces.forEach((place, piece) => squares[place] = piece);
    return squares.join();
  }

  /// What is there if the network says [pieces], but each could also be what is in [orElse].
  List<({Object? piece, double certainty})> see(Map<int, String> pieces, Map<int, String> orElse) =>
      understand([_scores(withPieces(pieces), orElse: orElse)]);

  test('believes the network when it is sure', () {
    final squares = see({27: 'N', 30: 'N', 33: 'N', 2: 'q', 50: 'q'}, {});
    expect(
      _read(squares),
      '..q.k... ........ ........ ...N..N. .N...... ........ ..q..... ....K...',
    );
    expect(squares[0].certainty, greaterThan(0.95));
    // A third knight is a reason to look at all three.
    for (final place in [27, 30, 33, 2, 50]) {
      expect(squares[place].certainty, inInclusiveRange(0.5, 0.9));
    }
  });

  group('What a side hardly ever has is rather what is next likely:', () {
    for (final (what, pieces, orElse, place, expected) in const [
      ('a third rook', {24: 'R', 29: 'R', 35: 'R'}, {29: 'N'}, 29, 'N'),
      ('a third black knight', {24: 'n', 29: 'n', 35: 'n'}, {35: 'b'}, 35, 'b'),
      ('a second queen', {24: 'q', 29: 'q'}, {24: 'b'}, 24, 'b'),
      ('a second king', {24: 'K'}, {24: 'Q'}, 24, 'Q'),
      ('a second bishop on the same colour', {24: 'B', 26: 'B'}, {26: 'P'}, 26, 'P'),
      (
        'a ninth pawn',
        {16: 'P', 17: 'P', 18: 'P', 19: 'P', 20: 'P', 21: 'P', 22: 'P', 23: 'P', 24: 'P'},
        {24: 'B'},
        24,
        'B',
      ),
      ('a pawn on the last rank', {1: 'P'}, {1: 'B'}, 1, 'B'),
    ]) {
      test(what, () {
        final squares = see(pieces, orElse);
        expect(_letter('${squares[place].piece}'), expected);
        // Only the rules say so, and not the network.
        expect(squares[place].certainty, lessThan(0.9));
      });
    }

    test('but bishops on both colours are as usual', () {
      final squares = see({24: 'B', 27: 'B'}, {27: 'P'});
      expect(_letter('${squares[27].piece}'), 'B');
    });
  });

  test('a side without a king gets the piece that looks most like one', () {
    final pieces = withPieces({4: 'q', 27: 'q'});
    final squares = understand([
      _scores(pieces, orElse: {4: 'k'}),
    ]);
    expect(_letter('${squares[4].piece}'), 'k');
    expect(_letter('${squares[27].piece}'), 'q');
  });

  test('what looks different from another place is not sure', () {
    final bishop = _scores(withPieces({27: 'B'})), pawn = _scores(withPieces({27: 'P'}));
    final once = understand([bishop]), often = understand([bishop, bishop, pawn]);
    expect(once[27].certainty, greaterThan(0.9));
    expect(_letter('${often[27].piece}'), 'B');
    expect(often[27].certainty, lessThan(0.7));
    expect(often[28].certainty, closeTo(once[28].certainty, 0.001));
  });
}
