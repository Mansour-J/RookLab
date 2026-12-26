import 'package:dartchess/dartchess.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/puzzles.dart';

/// A mate in one for [side].
Puzzle shortPuzzle(String id, {int rating = 1000, Side side = Side.white}) => Puzzle.parse(
  side == Side.white
      ? '$id,$rating,6k1/5ppp/8/8/8/8/r4PPP/3R2K1 b - - 0 1,a2b2 d1d8,mateIn1'
      : '$id,$rating,3r2k1/5ppp/8/8/8/8/R4PPP/6K1 w - - 0 1,a2b2 d8d1,mateIn1',
);

/// Two moves for White: h2h3, and after the answer d1d8.
Puzzle longPuzzle(String id, {int rating = 1000}) =>
    Puzzle.parse('$id,$rating,6k1/5ppp/8/8/8/8/r4PPP/3R2K1 b - - 0 1,a2b2 h2h3 b2a2 d1d8,mateIn2');

/// A move that is legal and does not solve [exercise], which waits for a move. Null if there is none, as in
/// a position with a single legal move.
Move? wrongMoveIn(Exercise exercise) {
  final position = exercise.game.position;
  for (final MapEntry(key: from, value: targets) in position.legalMoves.entries) {
    for (final to in targets.squares) {
      final isPromotion = position.board.pawns.has(from) && SquareSet.backranks.has(to);
      final move = NormalMove(from: from, to: to, promotion: isPromotion ? Role.queen : null);
      if (exercise.attempt(move).wrong != null) return move;
    }
  }
  return null;
}
