import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_report.dart';

/// What the user sees while the game waits for them.
enum PauseStep {
  /// Their move, and the answer that makes it bad.
  answer,

  /// The position before it, and what would have been better.
  best,
}

/// What the engine has found out about a game, and whether the game waits because of that. Never changes.
final class Coach {
  const Coach({this.found = const {}, this.pause});

  /// What the engine thinks of the positions that it has looked at, by the number of moves that led there.
  final Map<int, AnalysedPosition> found;

  /// Null unless the user has to decide what to do about their last move.
  final PauseStep? pause;

  Coach withPause(PauseStep? pause) => Coach(found: found, pause: pause);

  /// Adds what the engine thinks of the last position of [game].
  Coach knowing(Game game, AnalysedPosition position) =>
      Coach(found: {...found, game.moves.length: position}, pause: pause);

  /// Adds the last position of [game], if the best move has led there. It is as good as the one before, so
  /// nobody has to look at it again. Returns null after any other move.
  Coach? afterBestMove(Game game) {
    final MoveNode(:move, :side) = game.moves.last;
    final before = found[game.moves.length - 1];
    if (before == null || before.line.firstOrNull != move) return null;
    return knowing(
      game,
      AnalysedPosition(switch (before.score) {
        MateScore(:final winner, :final moves) when winner == side => MateScore(winner, moves - 1),
        final score => score,
      }, before.line.sublist(1)),
    );
  }

  /// What is still true of [game], after moves have been taken back.
  Coach before(Game game) => Coach(
    found: {
      for (final MapEntry(key: played, value: position) in found.entries)
        if (played <= game.moves.length) played: position,
    },
  );

  /// What the last move of [game] was worth. Null unless the positions before and after it are known.
  ReviewedMove? review(Game game) => _review(game, previous: _review(game.back()));

  ReviewedMove? _review(Game game, {ReviewedMove? previous}) {
    final played = game.moves.length;
    return switch ((found[played - 1], found[played])) {
      (final before?, final after?) => ReviewedMove(
        game.moves.last,
        positionBefore: game.back().position,
        before: before,
        after: after,
        previous: previous,
      ),
      _ => null,
    };
  }

  /// How [game] stands in the position at which it is opened. While the engine is still looking at that, it
  /// is as it was a move ago. Null if that is not known either.
  Score? scoreOf(Game game) {
    if (game.status case GameOver(:final winner)) {
      return winner == null ? const PawnScore(0) : MateScore(winner, 0);
    }
    final played = game.moves.length;
    return (found[played] ?? found[played - 1] ?? found[played - 2])?.score;
  }
}
