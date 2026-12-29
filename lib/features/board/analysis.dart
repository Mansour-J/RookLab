import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/threat.dart';

/// What the engine has to say about the position on the board.
@immutable
final class Analysis {
  const Analysis({
    this.task,
    this.evaluation,
    this.isThinking = false,
    this.hasFailed = false,
    this.engineName,
  });

  /// Null when the game is over, and there is nothing left to think about.
  final EngineTask? task;

  /// Null until the engine has something to say.
  final Evaluation? evaluation;

  final bool isThinking;

  /// Whether the engine does not work.
  final bool hasFailed;

  /// Null if it can only be Stockfish.
  final String? engineName;

  Analysis _with({Evaluation? evaluation, bool isThinking = false, bool hasFailed = false}) =>
      Analysis(
        task: task,
        evaluation: evaluation ?? this.evaluation,
        isThinking: isThinking,
        hasFailed: hasFailed,
        engineName: engineName,
      );
}

/// What to ask the engine. Does not change when only other parts of the game do.
final _taskProvider = Provider.autoDispose<EngineTask?>((ref) {
  final game = ref.watch(boardControllerProvider.select((state) => state.game));
  if (game.status is GameOver) return null;
  return EngineTask.analysis(
    ref.watch(boardLimitProvider),
    start: game.start.position,
    moves: game.moves.map((node) => node.move),
    position: game.position,
    lines: ref.watch(engineLinesProvider),
  );
});

/// What an engine has said about a position, and the limit at which it stopped by itself, if it has.
typedef _Known = ({Evaluation evaluation, EngineLimit? limit});

/// The engine runs for as long as someone watches this. On phones it rests while they are not visible, and
/// on desktops if the user wants that.
final analysisProvider = NotifierProvider.autoDispose<AnalysisController, Analysis>(
  AnalysisController.new,
);

class AnalysisController extends Notifier<Analysis> {
  /// How many positions to remember, for going back and forth in a game.
  static const _maxKnown = 500;

  /// What the engine said about positions, the one that was needed last at the end.
  final _known = <String, _Known>{};

  /// Which engine that was, and where it looks things up. Another one may see it differently.
  (String?, String?)? _source;

  StreamSubscription<Evaluation>? _search;

  /// Whether the user wants the engine to go beyond the limit in the settings.
  EngineTask? _unlimited;

  @override
  Analysis build() {
    final canGoOn = !ref.watch(engineDeviceProvider).isPhone;
    if (!canGoOn || !ref.watch(thinksWhileHiddenProvider)) {
      final visibility = AppLifecycleListener(onHide: _stop, onShow: _restart);
      ref.onDispose(visibility.dispose);
    }
    ref
      ..onDispose(_stop)
      ..onCancel(_stop)
      // Riverpod does not allow this during the call itself.
      ..onResume(() => scheduleMicrotask(_restart));

    final task = ref.watch(_taskProvider);
    if (task == null) return const Analysis();
    final isChess960 = ref.watch(
      boardControllerProvider.select((state) => state.game.start.position.castlesAsInChess960),
    );
    final engine = ref.watch(boardEngineProvider(isChess960));
    // While it starts, this still has the previous engine or its failure.
    final isStarting = engine.isLoading;
    if (engine.value case final engine? when !isStarting) _forgetOthers(engine);
    final known = _recall(task);
    final evaluation = known?.evaluation;
    // Both need the engine, and the threat is found at once.
    final isWaiting =
        ref.watch(threatIsShownProvider) &&
        ref.watch(threatProvider.select((threat) => threat.isLooking));
    final name = _nameOf(engine.value);
    if (engine.hasError && !isStarting) {
      return Analysis(task: task, evaluation: evaluation, hasFailed: true, engineName: name);
    }

    final limit = task == _unlimited ? EngineLimit.none : task.limit;
    final isDone = known != null && _isEnough(known, limit);
    if (!isDone && !isStarting && !isWaiting) _start(task, limit, engine.requireValue);
    return Analysis(task: task, evaluation: evaluation, isThinking: !isDone, engineName: name);
  }

  String? _nameOf(Engine? engine) {
    if (ref.watch(ownEngineProvider) == null) return null;
    final own = ref.watch(ownEngineInUseProvider);
    return own == null || (engine?.isTrusted ?? false) ? 'Stockfish' : own.name;
  }

  static bool _isEnough(_Known known, EngineLimit limit) {
    if (known.limit case final reached? when reached.covers(limit)) return true;
    final EngineLimit(:depth) = limit;
    return depth != null && known.evaluation.depth >= depth;
  }

  /// Goes on beyond the limit in the settings, until [stop].
  void lookFurther() {
    _unlimited = state.task;
    ref.invalidateSelf();
  }

  void stop() {
    _stop();
    _unlimited = null;
    state = state._with();
  }

  void _restart() {
    if (ref.mounted) ref.invalidateSelf();
  }

  void tryAgain() => ref.invalidate(engineProvider);

  void _start(EngineTask task, EngineLimit limit, Engine engine) {
    _stop();
    _search = engine
        .analyse(task.to(limit))
        .listen(
          (evaluation) {
            // It starts from the beginning even if it has been here before.
            if (evaluation.depth < (state.evaluation?.depth ?? 0)) return;
            _remember(task, (evaluation: evaluation, limit: _known[task.command]?.limit));
            state = state._with(evaluation: evaluation, isThinking: true);
          },
          onError: (_) {
            if (engine.isTrusted) {
              state = state._with(hasFailed: true);
            } else {
              // Stockfish takes over.
              ref.read(engineTroublesProvider.notifier).add(EngineTrouble.ownEngine);
            }
          },
          onDone: () {
            if (state.hasFailed) return;
            if (state.evaluation case final evaluation?) {
              _remember(task, (evaluation: evaluation, limit: limit));
            }
            state = state._with();
          },
          cancelOnError: true,
        );
  }

  void _stop() {
    unawaited(_search?.cancel());
    _search = null;
  }

  void _forgetOthers(Engine engine) {
    final source = (engine.name, engine.tables);
    if (source != _source) _known.clear();
    _source = source;
  }

  _Known? _recall(EngineTask task) {
    final known = _known.remove(task.command);
    if (known == null) return null;
    _known[task.command] = known;
    final (:evaluation, :limit) = known;
    if (evaluation.lines.length < task.expectedLines) return null;
    return (
      evaluation: Evaluation(
        depth: evaluation.depth,
        lines: evaluation.lines.take(task.lines).toList(),
      ),
      limit: limit,
    );
  }

  void _remember(EngineTask task, _Known known) {
    _known
      ..remove(task.command)
      ..[task.command] = known;
    if (_known.length > _maxKnown) _known.remove(_known.keys.first);
  }
}
