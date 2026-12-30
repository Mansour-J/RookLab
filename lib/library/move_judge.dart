import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_report.dart';

/// What to say about an attempt to find a good move.
enum Verdict { best, good, wrong }

/// Judges the only move of [game]. Its first position is one that the engine knows as [before], from an
/// analysis with this [limit].
///
/// There can be more than one good move, so the engine looks at any that it would not have played
/// itself. Without an [engine], only its first choice counts. Returns null if the engine gets something
/// else to do before it has an answer.
Future<Verdict?> judgeMove(
  Game game, {
  required AnalysedPosition before,
  required EngineLimit limit,
  required Engine? engine,
}) async {
  final node = game.moves.last;
  if (node.move == before.line.firstOrNull) return Verdict.best;
  if (game.status case GameOver(winner: _?)) return Verdict.best;

  final Evaluation? answer;
  if (game.status is GameOver) {
    answer = null;
  } else {
    if (engine == null) return Verdict.wrong;
    answer = await _askAbout(game, engine, limit);
    if (answer == null) return null;
  }
  final after = AnalysedPosition(answer?.best.score ?? const PawnScore(0));

  bool isGoodIfBestIs(Score best) =>
      ReviewedMove(
        node,
        positionBefore: game.start.position,
        before: AnalysedPosition(best),
        after: after,
      ).judgement ==
      null;

  if (isGoodIfBestIs(before.score)) return Verdict.good;
  if (answer == null || _isAsThorough(answer, before, limit)) return Verdict.wrong;
  // The analysis may have seen more than the engine does now. A move that only seems to be worse because of
  // that must not be called wrong, so the best one is looked at in the same way.
  final best = game.toStart().play(before.line.first);
  if (best.status is GameOver) return Verdict.wrong;
  final other = await _askAbout(best, engine!, limit);
  if (other == null) return null;
  return isGoodIfBestIs(other.best.score) ? Verdict.good : Verdict.wrong;
}

/// Nobody wants to wait longer after a move, however long the analysis took.
const _patience = Duration(seconds: 5);

Future<Evaluation?> _askAbout(Game game, Engine engine, EngineLimit limit) => engine.evaluate(
  EngineTask.analysis(
    limit.within(_patience),
    start: game.start.position,
    moves: game.moves.map((node) => node.move),
    position: game.position,
    lines: 1,
  ),
);

/// Whether the [answer] can be compared with what the analysis said [before]. A depth is the same every
/// time. How far the engine gets in some time is not, and nor is what it finds in tablebases, which may
/// have been on another computer.
bool _isAsThorough(Evaluation answer, AnalysedPosition before, EngineLimit limit) {
  if (before.line.isEmpty) return true;
  final isFromTablebase = before.score is PawnScore && before.score.winner != null;
  return limit == EngineLimit(depth: limit.depth) &&
      answer.depth >= (limit.depth ?? 0) &&
      !isFromTablebase;
}

/// Judges moves with whatever engine there is.
final moveJudgeProvider = Provider<MoveJudge>(MoveJudge._);

class MoveJudge {
  MoveJudge._(this._ref);

  final Ref _ref;

  /// Whether the user did not want to download the engine. They are not asked again at every move.
  bool _isRefused = false;

  /// Like [judgeMove]. Starts the engine for as long as it takes, asks again if something else came in
  /// between, and does without the engine if that does not work. Returns null once the answer is no
  /// longer needed.
  Future<Verdict?> judge(
    Game game, {
    required AnalysedPosition before,
    required EngineLimit limit,
    required bool Function() isNeeded,
  }) async {
    if (_isRefused && !_ref.read(isReadyProvider(Download.stockfish))) {
      return judgeMove(game, before: before, limit: limit, engine: null);
    }
    final listening = _ref.listen(engineProvider, (_, _) {});
    try {
      while (isNeeded()) {
        Engine? engine;
        try {
          engine = await _ref.read(engineProvider.future);
        } on Exception catch (error) {
          _isRefused = error is MissingDownload;
          engine = null;
        }
        if (!isNeeded()) return null;
        Verdict? verdict;
        try {
          verdict = await judgeMove(game, before: before, limit: limit, engine: engine);
        } on EngineException {
          verdict = await judgeMove(game, before: before, limit: limit, engine: null);
        }
        if (verdict != null) return verdict;
        await engine?.whenFree();
        // Lets a new engine take the place of the old one.
        await Future<void>.delayed(Duration.zero);
      }
      return null;
    } finally {
      listening.close();
    }
  }
}
