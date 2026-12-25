import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game_status.dart';

/// A move that was played, and what it led to.
final class PlayedMove {
  const PlayedMove({required this.move, required this.san, required this.position});

  final Move move;

  /// The move in standard algebraic notation, such as `Nf3+`.
  final String san;

  /// The position after the move.
  final Position position;

  /// The move with its number, such as `12. Nf3` for White or `12… Nf6` for Black.
  String get numbered => switch (position.turn) {
    Side.black => '${position.fullmoves}. $san',
    Side.white => '${position.fullmoves - 1}… $san',
  };
}

/// A sequence of legal moves from a starting position.
///
/// Lines are immutable: [play] returns a new one.
final class GameLine {
  GameLine([this.start = Chess.initial]) : moves = const [];

  GameLine._(this.start, List<PlayedMove> moves) : moves = List.unmodifiable(moves);

  final Position start;
  final List<PlayedMove> moves;

  /// The position after the last move.
  Position get position => moves.isEmpty ? start : moves.last.position;

  late final GameStatus status = GameStatus.of([start, for (final move in moves) move.position]);

  /// This line continued with [move].
  ///
  /// Throws a [PlayException] if the move is illegal. A line whose [status] is [GameOver] can still
  /// be continued if legal moves remain, as after a fivefold repetition: whether to allow that is up
  /// to the caller.
  GameLine play(Move move) {
    // dartchess accepts a pawn move to the last rank that does not say what to promote to, and
    // would leave the pawn standing there.
    if (move case NormalMove(:final from, :final to, promotion: null)
        when position.board.pawns.has(from) && SquareSet.backranks.has(to)) {
      throw PlayException('${move.uci} must name a promotion piece, in position ${position.fen}');
    }

    final (next, san) = position.makeSan(move);
    return GameLine._(start, [...moves, PlayedMove(move: move, san: san, position: next)]);
  }
}
