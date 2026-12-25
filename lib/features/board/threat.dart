import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/features/board/board_controller.dart';

/// What the other side would play if it were its turn.
final class Threat {
  const Threat({this.move, this.isLooking = false, this.hasFailed = false});

  /// Null until it is found, and when there is none.
  final MoveNode? move;

  final bool isLooking;

  /// Whether the engine does not work.
  final bool hasFailed;
}

/// The position with the other side to move, or null if the other side cannot have a threat.
final _positionProvider = Provider.autoDispose<Position?>((ref) {
  final game = ref.watch(boardControllerProvider.select((state) => state.game));
  return game.status is GameOver ? null : game.position.withOtherTurn;
});

/// Looks for the threat for as long as someone watches this. That is short, and comes before everything
/// else that the engine has to do.
final threatProvider = NotifierProvider.autoDispose<ThreatController, Threat>(ThreatController.new);

class ThreatController extends Notifier<Threat> {
  /// Enough to see what a person would call a threat, and found at once.
  static const _depth = 14;
  static const _time = Duration(milliseconds: 1500);

  static const _maxKnown = 500;
  final _known = <String, Move>{};

  StreamSubscription<Evaluation>? _search;

  @override
  Threat build() {
    ref.onDispose(_stop);
    final position = ref.watch(_positionProvider);
    if (position == null) return const Threat();
    if (_known[position.fen] case final move?) return Threat(move: _nodeOf(position, move));

    final engine = ref.watch(engineProvider);
    if (engine.isLoading) return const Threat(isLooking: true);
    if (engine.hasError) return const Threat(hasFailed: true);

    Move? best;
    _search = engine.requireValue
        .analyse(
          EngineTask(
            start: position,
            moves: const [],
            position: position,
            lines: 1,
            depth: _depth,
            time: _time,
          ),
        )
        .listen(
          (evaluation) => best = evaluation.best.moves.first,
          onError: (_) => state = const Threat(hasFailed: true),
          onDone: () {
            if (state.hasFailed) return;
            if (best case final best?) {
              if (_known.length >= _maxKnown) _known.remove(_known.keys.first);
              _known[position.fen] = best;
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
}
