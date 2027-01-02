import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'package:dartchess/dartchess.dart';

/// What was read on a square.
typedef FoundSquare = ({
  Piece? piece,

  /// From 0 to 1.
  double certainty,

  /// Whether it has another colour than it should, as those of the last move have on most websites.
  bool isMarked,
});

/// A chessboard that was found in a picture.
final class FoundBoard {
  FoundBoard({
    required List<Offset> corners,
    required List<FoundSquare> squares,
    this.bottom = Side.white,
    this.turn,
  }) : assert(corners.length == 4, 'A board has four corners'),
       assert(squares.length == Square.values.length, 'A board has 64 squares'),
       corners = List.unmodifiable(corners),
       squares = List.unmodifiable(squares);

  /// Where it is in the picture, in pixels: top left, top right, bottom right and bottom left of the board as it is
  /// printed.
  final List<Offset> corners;

  /// What is on a1, b1 and so on to h8. That depends on [bottom].
  final List<FoundSquare> squares;

  /// The side whose pieces start at the bottom of the picture, as far as one can tell.
  final Side bottom;

  /// Whose turn it is, if the picture says something about that.
  final Side? turn;

  late final Board board = [
    for (final (index, square) in squares.indexed)
      if (square.piece case final piece?) (Square(index), piece),
  ].fold(Board.empty, (board, it) => board.setPieceAt(it.$1, it.$2));

  /// How sure it is of the square that it is least sure of.
  late final double certainty = squares.map((it) => it.certainty).reduce(math.min);

  /// The same board, seen from the other side: what was a1 is h8.
  FoundBoard turned() => FoundBoard(
    corners: corners,
    squares: squares.reversed.toList(),
    bottom: bottom.opposite,
    turn: turn,
  );
}
