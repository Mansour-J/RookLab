import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/move_text.dart';

/// For the side that is not to move, and knows already what it wants to play next.
extension Premoves on Position {
  /// The position in which [text] can be read as the next move of that side.
  ///
  /// That is this one, as if it could move at once. But often it wants to take on a square where there is
  /// nothing to take yet, because it expects the other side to go there.
  Position toReadPremove(String text) {
    final now = copyWith(turn: turn.opposite, epSquare: null);
    if (readMove(text, now).isNotEmpty) return now;
    final typed = text.toLowerCase();
    for (final square in Square.values) {
      if (!typed.contains(square.name) || board.kings.has(square)) continue;
      final then = now.copyWith(
        board: board.setPieceAt(square, Piece(color: turn, role: Role.knight)),
      );
      if (readMove(text, then).any((move) => move.to == square)) return then;
    }
    return now;
  }
}
