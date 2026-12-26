import 'package:dartchess/dartchess.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/insights/tactics.dart';

// The rules in this folder for what makes a good puzzle, and their limits, come from earlier work of the
// same author. There they were compared with the puzzles of Lichess.

/// The rules only make sense if the engine compared this many moves.
const linesToCompare = 3;

/// How far ahead the solver has to be at every point. Less is no win.
const winningPoints = 200;

const _mate = 100000;

extension ScoreForSide on Score {
  /// In hundredths of a pawn, seen from [side]. A mate counts for more than anything else, and a quick one
  /// for more than a slow one.
  int pointsFor(Side side) => switch (this) {
    PawnScore(:final centipawns) => side == Side.white ? centipawns : -centipawns,
    MateScore(:final winner, :final moves) =>
      winner == side ? _mate - 100 * moves : 100 * moves - _mate,
  };

  /// In how many moves [side] gives mate, or null if it does not.
  int? mateFor(Side side) => switch (this) {
    MateScore(:final winner, :final moves) when winner == side => moves,
    _ => null,
  };

  double chancesFor(Side side) => side == Side.white ? winningChances : 1 - winningChances;
}

/// The moves that the engine compared where the solver has to move, the best first.
final class SolverChoice {
  SolverChoice(this.lines, this.side);

  final List<EngineLine> lines;
  final Side side;

  EngineLine get best => lines.first;
  Move get move => best.moves.first;

  late final int points = best.score.pointsFor(side);
  late final int? mate = best.score.mateFor(side);

  EngineLine? get _second => lines.elementAtOrNull(1);

  /// Next to a mate, everything else has to be clearly worse than winning.
  static const _maxPointsBesideMate = 168;

  /// Otherwise the best move has to be this much better than the next.
  static const _minLead = 100;

  /// Where one move gives mate, all others that do are right as well. So what counts is the best of those
  /// that do not: it must not win as easily.
  static const _maxChancesBesideMateInOne = 0.8;

  /// How much better an only move is, as a part of the winning chances.
  static const _minLeadOfOnlyMove = 0.35;

  /// Whether there is one clear answer. Several mates at once are.
  bool get isUnique {
    final second = _second;
    if (second == null) return true;
    if (mate == 1) return _isClearMateInOne;
    if (mate != null) return _isFarBehindMate(second);
    return points - second.score.pointsFor(side) >= _minLead;
  }

  /// Whether every other move spoils the win.
  bool get isOnlyMove {
    final second = _second;
    if (second == null) return true;
    if (alternatives().isNotEmpty) return false;
    if (mate == 1) return second.score.mateFor(side) != 1 && _isClearMateInOne;
    if (mate != null) return _isFarBehindMate(second);
    return best.score.chancesFor(side) - second.score.chancesFor(side) > _minLeadOfOnlyMove;
  }

  bool _isFarBehindMate(EngineLine line) =>
      line.score.mateFor(side) == null && line.score.pointsFor(side) <= _maxPointsBesideMate;

  bool get _isClearMateInOne {
    final other = lines.where((line) => line.score.mateFor(side) != 1).firstOrNull;
    // If there are only mates, there may be another good move after them that the engine did not show.
    return other == null
        ? lines.length < linesToCompare
        : other.score.chancesFor(side) <= _maxChancesBesideMateInOne;
  }

  /// Other moves that also win, and are right too. Not what was [played] in the game, because the puzzle
  /// is there to do better than that.
  List<Move> alternatives({Move? played}) => [
    for (final line in lines.skip(1))
      if (line.score.pointsFor(side) >= winningPoints && line.moves.first != played)
        line.moves.first,
  ];
}

/// How much [side] is ahead in material, in pawns.
int materialFor(Side side, Board board) => [
  for (final role in Role.values)
    if (role != Role.king)
      valueOf(role) * (board.piecesOf(side, role).size - board.piecesOf(side.opposite, role).size),
].reduce((a, b) => a + b);

/// How much more [side] has after [moves] than before them.
int materialWon(Position position, Iterable<Move> moves, Side side) {
  final after = moves.fold(position, (position, move) => position.play(move));
  return materialFor(side, after.board) - materialFor(side, position.board);
}
