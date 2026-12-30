import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

extension PieceCount on Position {
  /// Whether a side has more pieces than any game can give it: more than eight pawns, or more other pieces than
  /// pawns that could have become one.
  ///
  /// The rules still say what to do in such a position, and some composed ones are like that. But Stockfish 19
  /// ends itself when it gets one, and on phones the app with it. No move adds a piece, so a game that begins
  /// without this problem never gets it.
  bool get hasTooManyPieces => Side.values.any((side) {
    int count(Role role) => board.piecesOf(side, role).size;
    final promoted = [
      count(Role.queen) - 1,
      for (final role in const [Role.rook, Role.bishop, Role.knight]) count(role) - 2,
    ].map((extra) => math.max(0, extra)).sum;
    return count(Role.pawn) + promoted > 8;
  });
}

extension on Iterable<int> {
  int get sum => fold(0, (sum, number) => sum + number);
}
