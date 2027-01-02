import 'dart:io';
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/scanner/eyes.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/network.dart';
import 'package:rooklab/scanner/understand.dart';

const _kinds = '.PNBRQKpnbrqk';

/// What the network would say if it was quite sure of this. [pieces] is as it is printed, from the top left.
BoardScores _scores(
  String pieces, {
  bool isBlackBelow = false,
  Map<int, String> orElse = const {},
}) {
  final squares = Float32List(64 * 14);
  for (final (place, piece) in pieces.replaceAll(RegExp(r'\s'), '').split('').indexed) {
    squares[place * 14 + _kinds.indexOf(piece)] = 10;
    squares[place * 14 + 13] = -5;
  }
  for (final MapEntry(key: place, value: piece) in orElse.entries) {
    squares[place * 14 + _kinds.indexOf(piece)] = 8;
  }
  return (
    squares: squares,
    board: Float32List.fromList([isBlackBelow ? 5 : -5, 9, 0, 0, 0, 9]),
    shapes: Float32x4List(64),
  );
}

FoundBoard _boardFrom(BoardScores scores) => boardFrom(
  understand([
    [scores],
  ]).single,
  [scores],
  _corners,
);

const _corners = [Offset.zero, Offset(80, 0), Offset(80, 80), Offset(0, 80)];

FoundBoard _board(String pieces, {List<String> marked = const []}) {
  final board = Board.parseFen(pieces);
  return FoundBoard(
    corners: _corners,
    squares: [
      for (final square in Square.values)
        (piece: board.pieceAt(square), certainty: 1, isMarked: marked.contains(square.name)),
    ],
  );
}

Side? _turn(String pieces, List<String> marked) => turnFrom(_board(pieces, marked: marked).squares);

FoundBoard _at(double x, double y) => FoundBoard(
  corners: [for (final it in _corners) it + Offset(x, y)],
  squares: _board('8/8/8/8/8/8/8/8').squares,
);

void main() {
  const start =
      'rnbqkbnr pppppppp ........ ........ '
      '....P... ........ PPPP.PPP RNBQKBNR';

  group('What the network says becomes a board', () {
    test('with White at the bottom', () {
      final board = _boardFrom(_scores(start));
      expect(board.board.fen, 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR');
      expect(board.bottom, Side.white);
      expect(board.corners, _corners);
      expect(board.certainty, greaterThan(0.99));
      expect(board.turn, isNull);
    });

    test('with Black at the bottom', () {
      final turned = start.replaceAll(' ', '').split('').reversed.join();
      final board = _boardFrom(_scores(turned, isBlackBelow: true));
      expect(board.board.fen, 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR');
      expect(board.bottom, Side.black);
    });

    test('with what is next likely instead of a second king', () {
      const kings = '....k... ........ ........ ...K.... ........ ........ ........ ....K...';
      // The one on d5 could be a queen as well.
      final board = _boardFrom(_scores(kings, orElse: {27: 'Q'}));
      expect(board.board.fen, '4k3/8/8/3Q4/8/8/8/4K3');
      expect(board.squares[Square.d5].certainty, lessThan(0.95));
      expect(board.squares[Square.e1].certainty, greaterThan(0.99));
    });

    test('with a king that looks a bit like a queen, if there is no other', () {
      const queens = '....q... ........ ........ ...q.... ........ ........ ........ ....K...';
      final board = _boardFrom(_scores(queens, orElse: {4: 'k'}));
      expect(board.board.fen, '4k3/8/8/3q4/8/8/8/4K3');
    });

    test('without pawns where none can be', () {
      const pawn = 'P...k... ........ ........ ........ ........ ........ ........ ....K...';
      final board = _boardFrom(_scores(pawn, orElse: {0: 'B'}));
      expect(board.board.fen, 'B3k3/8/8/8/8/8/8/4K3');
    });
  });

  group('The squares of the last move say whose turn it is', () {
    const afterE4 = 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR';

    test('if there are two, and what moved stands on one of them', () {
      expect(_turn(afterE4, ['e2', 'e4']), Side.black);
      expect(_turn('rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR', ['e7', 'e5']), Side.white);
    });

    test('but not if there are more or fewer, or if both or none have a piece', () {
      expect(_turn(afterE4, []), isNull);
      expect(_turn(afterE4, ['e4']), isNull);
      expect(_turn(afterE4, ['e2', 'e3', 'e4']), isNull);
      expect(_turn(afterE4, ['e3', 'e2']), isNull);
      expect(_turn(afterE4, ['d2', 'e4']), isNull);
    });

    test('and not if the side that moved would be in check', () {
      expect(_turn('4k3/8/8/8/4r3/8/3P4/4K3', ['d2', 'd1']), isNull);
    });
  });

  test('boards are in the order in which one reads them', () {
    // Those beside each other are hardly ever at exactly the same height.
    final boards = [_at(200, 210), _at(100, 0), _at(0, 205), _at(200, 12), _at(0, 8)];
    expect(inReadingOrder(boards).map((it) => it.corners.first), const [
      Offset(0, 8),
      Offset(100, 0),
      Offset(200, 12),
      Offset(0, 205),
      Offset(200, 210),
    ]);
    expect(inReadingOrder([]), isEmpty);
  });

  test('a damaged file is not taken for eyes', () {
    final file = File('assets/scanner/eyes.bin').readAsBytesSync();
    ByteData part(int length) =>
        ByteData.sublistView(Uint8List.fromList([...file, 0, 0, 0, 0]), 0, length);
    expect(() => Eyes.read(part(0)), throwsFormatException);
    expect(() => Eyes.read(part(1000)), throwsFormatException);
    expect(() => Eyes.read(part(file.length - 1)), throwsFormatException);
    expect(() => Eyes.read(part(file.length + 4)), throwsFormatException);
  });
}
