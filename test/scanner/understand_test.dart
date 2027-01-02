import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/scanner/network.dart';
import 'package:rooklab/scanner/understand.dart';

const _kinds = '.PNBRQKpnbrqk';

/// What the network would say about these pieces, from the top left. There are seven between what it is sure of and
/// everything else, and two if it could also be what is in [orElse].
///
/// Two squares look alike if they have the same letter in [looksLike]. Where nothing is said, it is the piece.
BoardScores _scores(
  String pieces, {
  Map<int, String> orElse = const {},
  Map<int, String> looksLike = const {},
}) {
  final squares = Float32List(64 * 14);
  for (final (place, piece) in pieces.replaceAll(' ', '').split('').indexed) {
    squares[place * 14 + _kinds.indexOf(piece)] = 7;
  }
  for (final MapEntry(key: place, value: piece) in orElse.entries) {
    squares[place * 14 + _kinds.indexOf(piece)] = 5;
  }
  final shapes = Float32List(64 * 128);
  for (final (place, piece) in pieces.replaceAll(' ', '').split('').indexed) {
    shapes[place * 128 + (looksLike[place] ?? piece).codeUnitAt(0)] = 1;
  }
  return (squares: squares, board: Float32List(6), shapes: Float32x4List.sublistView(shapes));
}

String _read(List<Understood> squares) =>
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

  /// What is there if the network says [pieces], but some could also be what is in [orElse]. Those look like none of the
  /// others.
  List<Understood> see(Map<int, String> pieces, Map<int, String> orElse) => understand([
    [
      _scores(
        withPieces(pieces),
        orElse: orElse,
        looksLike: orElse.map((place, _) => MapEntry(place, 'x')),
      ),
    ],
  ]).single;

  group('When the network is sure, it is right about what is rare:', () {
    for (final (what, pieces) in const [
      ('two queens', {2: 'q', 50: 'q', 51: 'q'}),
      ('three knights', {27: 'N', 30: 'N', 33: 'N'}),
      ('two bishops on the same colour', {27: 'B', 29: 'B'}),
      ('no king', {4: '.', 60: '.', 20: 'Q', 21: 'r'}),
    ]) {
      test(what, () {
        final squares = see(pieces, {});
        final expected = withPieces(pieces);
        expect(_read(squares).replaceAll(' ', ''), expected);
        // What is rare is worth a look, but not the rest of the board.
        expect(squares.map((it) => it.certainty), everyElement(greaterThan(0.85)));
        expect(squares.where((it) => it.certainty < 0.9), hasLength(lessThan(4)));
      });
    }
  });

  group('What a side hardly ever has is rather what is next likely:', () {
    for (final (what, pieces, orElse, place, expected) in const [
      ('a third rook', {24: 'R', 29: 'R', 35: 'R'}, {29: 'N'}, 29, 'N'),
      ('a third black knight', {24: 'n', 29: 'n', 35: 'n'}, {35: 'b'}, 35, 'b'),
      ('a second queen', {24: 'q', 29: 'q'}, {24: 'b'}, 24, 'b'),
      ('a second king', {24: 'K'}, {24: 'Q'}, 24, 'Q'),
      ('a third bishop', {24: 'B', 27: 'B', 29: 'B'}, {29: 'P'}, 29, 'P'),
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
  });

  test('a side without a king gets the piece that looks most like one', () {
    final pieces = withPieces({4: 'q', 27: 'q'});
    final squares = understand([
      [
        _scores(pieces, orElse: {4: 'k'}, looksLike: {4: 'x'}),
      ],
    ]).single;
    expect(_letter('${squares[4].piece}'), 'k');
    expect(_letter('${squares[27].piece}'), 'q');
  });

  test('what looks different from another place is not sure', () {
    final bishop = _scores(withPieces({27: 'B'})), pawn = _scores(withPieces({27: 'P'}));
    final [once, often] = [
      for (final looks in [
        [bishop],
        [bishop, bishop, pawn],
      ])
        understand([looks]).single,
    ];
    expect(once[27].certainty, greaterThan(0.9));
    expect(_letter('${often[27].piece}'), 'B');
    expect(often[27].certainty, lessThan(0.7));
    expect(often[28].certainty, closeTo(once[28].certainty, 0.001));
  });

  group('Squares of a picture that look alike', () {
    // On the first board, the network takes a knight for a rook, but is not sure. On the second one, it knows two.
    final first = withPieces({27: 'R'}), second = withPieces({20: 'N', 42: 'N'});

    test('are the same piece, also on other boards', () {
      for (final (lookalike, expected) in [('N', 'N'), ('x', 'R')]) {
        final [board, other] = understand([
          [
            _scores(first, orElse: {27: 'N'}, looksLike: {27: lookalike}),
          ],
          [_scores(second)],
        ]);
        expect(_letter('${board[27].piece}'), expected);
        expect(_letter('${other[20].piece}'), 'N');
        expect(other[20].certainty, greaterThan(0.9));
        // What only the other squares say is not sure.
        if (expected == 'N') expect(board[27].certainty, lessThan(0.5));
      }
    });

    test('do not change what is empty', () {
      final [board] = understand([
        [_scores(rest)],
      ]);
      expect(_read(board), rest);
    });

    test('are not there without a board', () => expect(understand([]), isEmpty));
  });
}
