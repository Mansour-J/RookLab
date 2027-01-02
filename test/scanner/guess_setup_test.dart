import 'dart:ui' show Offset;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/guess_setup.dart';

FoundBoard _found(String pieces, {Side? turn}) {
  final board = Board.parseFen(pieces);
  return FoundBoard(
    corners: const [Offset.zero, Offset(8, 0), Offset(8, 8), Offset(0, 8)],
    squares: [
      for (final square in Square.values)
        (piece: board.pieceAt(square), certainty: 1, isMarked: false),
    ],
    turn: turn,
  );
}

void main() {
  String guess(String pieces, {Side? turn}) => guessSetup(_found(pieces, turn: turn)).fen;

  test('lets a side castle whose king and rook have not moved, as far as one can see', () {
    expect(guess('r3k2r/8/8/8/8/8/8/R3K2R'), 'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
    expect(guess('4kr2/8/8/8/8/8/8/1R2K2R'), '4kr2/8/8/8/8/8/8/1R2K2R w K - 0 1');
    expect(guess('r2k3r/8/8/8/8/8/8/R3k2R'), 'r2k3r/8/8/8/8/8/8/R3k2R w - - 0 1');
  });

  test('says whose turn it is', () {
    expect(guess('4k3/8/8/8/8/8/8/4K3', turn: Side.black), contains(' b '));
    expect(guess('4k3/8/8/8/4R3/8/8/4K3'), contains(' b '));
    expect(guess('4k3/8/8/8/4r3/8/8/4K3'), contains(' w '));
    expect(guess('8/8/8/8/8/8/8/8'), contains(' w '));
  });
}
