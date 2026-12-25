import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_report.dart';

/// What to say about an attempt to find a good move.
enum Verdict { best, good, wrong }

/// Judges the only move of [game]. Its first position is one that the engine knows as [before].
///
/// There can be more than one good move, so the engine looks at any that it would not have played
/// itself. Without an [engine], only its first choice counts. Returns null if the engine gets something
/// else to do before it has an answer.
Future<Verdict?> judgeMove(
  Game game, {
  required AnalysedPosition before,
  required int depth,
  required Engine? engine,
}) async {
  final node = game.moves.last;
  if (node.move == before.line.firstOrNull) return Verdict.best;

  final Score score;
  if (game.status case GameOver(:final winner)) {
    if (winner != null) return Verdict.best;
    score = const PawnScore(0);
  } else {
    if (engine == null) return Verdict.wrong;
    Evaluation? evaluation;
    final results = engine.analyse(
      EngineTask(
        start: game.start.position,
        moves: game.moves.map((node) => node.move),
        position: game.position,
        lines: 1,
        depth: depth,
      ),
    );
    await for (final result in results) {
      evaluation = result;
    }
    if (evaluation == null) return null;
    score = evaluation.best.score;
  }
  final review = ReviewedMove(
    node,
    positionBefore: game.start.position,
    before: before,
    after: AnalysedPosition(score),
  );
  return review.judgement == null ? Verdict.good : Verdict.wrong;
}
