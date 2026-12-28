import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';

/// Which games are being analysed.
final class AnalyserState {
  const AnalyserState({this.waiting = const [], this.done = 0, this.total = 1, this.failed});

  /// The games to analyse. The engine is at the first.
  final List<String> waiting;

  /// How many positions of the first game have been analysed, and how many there are.
  final int done;
  final int total;

  /// The game at which the engine broke down, if it did.
  final String? failed;

  /// How far the analysis of a game is, from 0 to 1. Null if it is not going to be analysed.
  double? progressOf(String id) => switch (waiting.indexOf(id)) {
    -1 => null,
    0 => done / total,
    _ => 0,
  };
}

/// Analyses whole games, one after the other. This goes on while other screens are open, but what the
/// user looks at on the board comes first.
final gameAnalyserProvider = NotifierProvider<GameAnalyser, AnalyserState>(GameAnalyser.new);

class GameAnalyser extends Notifier<AnalyserState> {
  bool _isRunning = false;
  StreamSubscription<Evaluation>? _search;

  /// Ends the search that is running, if it is no longer needed.
  Completer<Evaluation?>? _answer;

  @override
  AnalyserState build() {
    ref
      ..onDispose(_stopSearch)
      // What was missing is there now, so nothing is wrong any more.
      ..listen(isReadyProvider(Download.stockfish), (_, isReady) {
        if (isReady && state.failed != null) state = const AnalyserState();
      });
    return const AnalyserState();
  }

  /// Analyses the games after those that are waiting already.
  void analyse(Iterable<String> ids) {
    state = AnalyserState(
      waiting: {...state.waiting, ...ids}.toList(),
      done: state.done,
      total: state.total,
    );
    if (!_isRunning) unawaited(_run());
  }

  void cancel(String id) {
    final isCurrent = state.waiting.firstOrNull == id;
    state = AnalyserState(
      waiting: state.waiting.where((other) => other != id).toList(),
      done: isCurrent ? 0 : state.done,
      total: isCurrent ? 1 : state.total,
    );
    if (isCurrent) _stopSearch();
  }

  void _stopSearch() {
    unawaited(_search?.cancel());
    _search = null;
    if (_answer case final answer? when !answer.isCompleted) answer.complete(null);
  }

  bool _isNeeded(String id) => ref.mounted && state.waiting.firstOrNull == id;

  Future<void> _run() async {
    _isRunning = true;
    // The engine runs for as long as this listens to it.
    final engine = ref.listen(engineProvider, (_, _) {});
    // The user may have said no to the download before, but this is something new that they want.
    if (engine.read().error is MissingDownload) ref.invalidate(engineProvider);
    try {
      while (ref.mounted && state.waiting.isNotEmpty) {
        final id = state.waiting.first;
        try {
          await _analyse(id);
          if (ref.mounted) cancel(id);
        } on Exception catch (error) {
          // Without an engine there is no point in going on with the others. The next attempt gets a new one.
          if (!ref.mounted) return;
          state = AnalyserState(failed: id);
          // That would ask for the download once more.
          if (error is! MissingDownload) ref.invalidate(engineProvider);
        }
      }
    } finally {
      engine.close();
      _isRunning = false;
    }
  }

  Future<void> _analyse(String id) async {
    final library = ref.read(gameLibraryProvider.notifier);
    final stored = library.read(id);
    if (stored == null) return;
    final game = stored.game.toStart();
    final moves = game.toEnd().moves;
    final depth = ref.read(gameDepthProvider);
    final positions = <AnalysedPosition>[];

    // From the end to the start: what the engine has seen of the later positions helps it to judge the
    // earlier ones.
    for (var played = moves.length; played >= 0; played--) {
      state = AnalyserState(
        waiting: state.waiting,
        done: positions.length,
        total: moves.length + 1,
      );
      final position = await _judge(game.start, moves.take(played).toList(), depth, id);
      if (position == null || !_isNeeded(id)) return;
      positions.add(position);
    }
    // It may have been deleted in the meantime.
    if (library.row(id) == null) return;
    library.setAnalysis(
      id,
      game,
      GameAnalysis(depth: depth, positions: positions.reversed.toList()),
    );
  }

  /// Null if the analysis is no longer needed.
  Future<AnalysedPosition?> _judge(
    GameNode start,
    List<MoveNode> moves,
    int depth,
    String id,
  ) async {
    final position = (moves.lastOrNull ?? start).position;
    final status = GameStatus.of([start.position, for (final move in moves) move.position]);
    if (status case GameOver(:final winner)) {
      return AnalysedPosition(winner == null ? const PawnScore(0) : MateScore(winner, 0));
    }
    final task = EngineTask(
      start: start.position,
      moves: moves.map((node) => node.move),
      position: position,
      lines: 1,
      depth: depth,
    );
    while (_isNeeded(id)) {
      final engine = await ref.read(engineProvider.future);
      if (!_isNeeded(id)) return null;
      Evaluation? last;
      final answer = _answer = Completer<Evaluation?>();
      _search = engine
          .analyse(task, inBackground: true)
          .listen(
            (evaluation) => last = evaluation,
            onError: answer.completeError,
            onDone: () {
              if (!answer.isCompleted) answer.complete(last);
            },
            cancelOnError: true,
          );
      final evaluation = await answer.future;
      _search = null;
      if (!_isNeeded(id)) return null;
      // The settings of the engine have changed, and there is a new one.
      final current = ref.read(engineProvider);
      if (current.isLoading || !identical(current.value, engine)) continue;
      if (evaluation == null) throw const FormatException('The engine has nothing to say');
      return AnalysedPosition(evaluation.best.score, evaluation.best.moves);
    }
    return null;
  }
}
