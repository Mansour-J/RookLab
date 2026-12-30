import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/engine/piece_count.dart';
import 'package:rooklab/engine/tablebases.dart';

/// What the other side would play if it were its turn.
final class Threat {
  const Threat({this.move, this.isLooking = false, this.hasFailed = false});

  /// Null until it is found, and when there is none.
  final MoveNode? move;

  final bool isLooking;

  /// Whether the engine does not work.
  final bool hasFailed;
}

/// Asks for the best move of the side that is *not* to move in [position]. In check there is none. Without a
/// position there is nothing to look for right now, but the engine stays ready.
///
/// With [isInFront] this is for the analysis board, in a game that [isChess960] or not. It goes to the engine that
/// analyses there, so that both agree, and comes before everything else that this has to do. The user is asked for
/// the engine if it is not there. Everywhere else Stockfish looks for the threat, nothing waits for that, and
/// nothing is said when it is missing.
typedef ThreatSearch = ({Position? position, bool isInFront, bool isChess960});

/// Looks for the threat for as long as someone watches this. That is short.
final threatProvider = NotifierProvider.autoDispose.family<ThreatController, Threat, ThreatSearch>(
  ThreatController.new,
);

/// The moves found so far, by position. Going back and forth in a game needs no engine. On the analysis board they
/// are forgotten when the user chooses something else to find them with.
final _knownProvider = Provider.family<Map<String, Move>, bool>((ref, isInFront) {
  if (isInFront) {
    ref
      ..watch(ownEngineInUseProvider)
      ..watch(tablebaseFolderProvider);
  }
  return {};
});

class ThreatController extends Notifier<Threat> {
  ThreatController(this._task);

  final ThreatSearch _task;

  /// Enough to see what a person would call a threat, and found at once.
  static const _depth = 14;
  static const _time = Duration(milliseconds: 1500);

  static const _maxKnown = 500;

  StreamSubscription<Evaluation>? _search;

  @override
  Threat build() {
    if (ref.watch(restsWhileHiddenProvider)) {
      final visibility = AppLifecycleListener(onHide: _stop, onShow: _restart);
      ref.onDispose(visibility.dispose);
    }
    ref
      ..onDispose(_stop)
      // Nobody asks about this position any more. When the engine goes on to the next one, what it had found
      // until then must not pass for the answer.
      ..onCancel(_stop)
      // Riverpod does not allow this during the call itself.
      ..onResume(() => scheduleMicrotask(_restart));
    final (position: shown, :isInFront, :isChess960) = _task;
    final position = (shown?.hasTooManyPieces ?? false) ? null : shown?.withOtherTurn;
    final known = ref.watch(_knownProvider(isInFront));
    if (known[position?.fen] case final move?) return Threat(move: _nodeOf(position!, move));
    if (!isInFront && !ref.watch(isReadyProvider(Download.stockfish))) return const Threat();

    final starting = ref.watch(isInFront ? boardEngineProvider(isChess960) : engineProvider);
    // Only now, so that the engine does not stop and start again at every move.
    if (position == null) return const Threat();
    if (starting.isLoading) return const Threat(isLooking: true);
    if (starting.hasError) return const Threat(hasFailed: true);

    final engine = starting.requireValue;
    final limit = EngineLimit(depth: _depth, time: _time, nodes: ref.watch(engineNodesProvider));
    Move? best;
    _search = engine
        .analyse(
          EngineTask.analysis(
            ref.watch(thriftProvider)(limit),
            start: position,
            moves: const [],
            position: position,
            lines: 1,
            // Whatever helps in a game does without them.
            usesTables: isInFront,
          ),
          inBackground: !isInFront,
        )
        .listen(
          (evaluation) => best = evaluation.best.moves.first,
          onError: (_) {
            if (engine.isTrusted) {
              state = const Threat(hasFailed: true);
            } else {
              // Stockfish takes over, and looks for it again.
              ref.read(engineTroublesProvider.notifier).add(EngineTrouble.ownEngine);
            }
          },
          onDone: () {
            if (state.hasFailed) return;
            if (best case final best?) {
              if (known.length >= _maxKnown) known.remove(known.keys.first);
              known[position.fen] = best;
              state = Threat(move: _nodeOf(position, best));
            } else {
              state = const Threat();
            }
          },
          cancelOnError: true,
        );
    return const Threat(isLooking: true);
  }

  static MoveNode _nodeOf(Position position, Move move) => Game(position).play(move).moves.single;

  void _stop() {
    unawaited(_search?.cancel());
    _search = null;
  }

  void _restart() {
    if (ref.mounted && state.isLooking && _search == null) ref.invalidateSelf();
  }
}
