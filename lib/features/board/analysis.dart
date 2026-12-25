import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/threat.dart';

/// What the engine has to say about the position on the board.
@immutable
final class Analysis {
  const Analysis({this.task, this.evaluation, this.isThinking = false, this.hasFailed = false});

  /// Null when the game is over, and there is nothing left to think about.
  final EngineTask? task;

  /// Null until the engine has something to say.
  final Evaluation? evaluation;

  final bool isThinking;

  /// Whether the engine does not work.
  final bool hasFailed;
}

/// What to ask the engine. Does not change when only other parts of the game do.
final _taskProvider = Provider.autoDispose<EngineTask?>((ref) {
  final game = ref.watch(boardControllerProvider.select((state) => state.game));
  if (game.status is GameOver) return null;
  return EngineTask(
    start: game.start.position,
    moves: game.moves.map((node) => node.move),
    position: game.position,
    lines: ref.watch(engineLinesProvider),
    depth: ref.watch(engineDepthProvider),
  );
});

/// The engine runs for as long as someone watches this, and rests while they are not visible.
final analysisProvider = NotifierProvider.autoDispose<AnalysisController, Analysis>(
  AnalysisController.new,
);

class AnalysisController extends Notifier<Analysis> {
  /// How many positions to remember, for going back and forth in a game.
  static const _maxKnown = 500;

  /// What the engine said about positions, the one that was needed last at the end.
  final _known = <String, Evaluation>{};

  StreamSubscription<Evaluation>? _search;

  /// Whether the user wants the engine to go beyond the depth in the settings.
  EngineTask? _unlimited;

  @override
  Analysis build() {
    final visibility = AppLifecycleListener(onHide: _stop, onShow: _restart);
    ref
      ..onDispose(visibility.dispose)
      ..onDispose(_stop)
      ..onCancel(_stop)
      // Riverpod does not allow this during the call itself.
      ..onResume(() => scheduleMicrotask(_restart));

    final task = ref.watch(_taskProvider);
    if (task == null) return const Analysis();
    final engine = ref.watch(engineProvider);
    final evaluation = _recall(task);
    // While it starts, this still has the previous engine or its failure.
    final isStarting = engine.isLoading;
    // Both need the engine, and the threat is found at once.
    final isWaiting =
        ref.watch(threatIsShownProvider) &&
        ref.watch(threatProvider.select((threat) => threat.isLooking));
    if (engine.hasError && !isStarting) {
      return Analysis(task: task, evaluation: evaluation, hasFailed: true);
    }

    final limit = task == _unlimited ? null : task.depth;
    final isDone = evaluation != null && limit != null && evaluation.depth >= limit;
    if (!isDone && !isStarting && !isWaiting) _start(task, limit);
    return Analysis(task: task, evaluation: evaluation, isThinking: !isDone);
  }

  /// Goes on beyond the depth in the settings, until [stop].
  void lookFurther() {
    _unlimited = state.task;
    ref.invalidateSelf();
  }

  void stop() {
    _stop();
    _unlimited = null;
    state = Analysis(task: state.task, evaluation: state.evaluation);
  }

  void _restart() {
    if (ref.mounted) ref.invalidateSelf();
  }

  void tryAgain() => ref.invalidate(engineProvider);

  void _start(EngineTask task, int? depth) {
    final engine = ref.read(engineProvider).requireValue;
    _stop();
    _search = engine
        .analyse(task.to(depth))
        .listen(
          (evaluation) {
            // It starts from the beginning even if it has been here before.
            if (evaluation.depth <= (state.evaluation?.depth ?? 0)) return;
            _remember(task, evaluation);
            state = Analysis(task: task, evaluation: evaluation, isThinking: true);
          },
          onError: (_) =>
              state = Analysis(task: task, evaluation: state.evaluation, hasFailed: true),
          onDone: () {
            if (!state.hasFailed) state = Analysis(task: task, evaluation: state.evaluation);
          },
          cancelOnError: true,
        );
  }

  void _stop() {
    unawaited(_search?.cancel());
    _search = null;
  }

  Evaluation? _recall(EngineTask task) {
    final known = _known.remove(task.command);
    if (known == null) return null;
    _known[task.command] = known;
    if (known.lines.length < task.expectedLines) return null;
    return Evaluation(depth: known.depth, lines: known.lines.take(task.lines).toList());
  }

  void _remember(EngineTask task, Evaluation evaluation) {
    _known
      ..remove(task.command)
      ..[task.command] = evaluation;
    if (_known.length > _maxKnown) _known.remove(_known.keys.first);
  }
}
