import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';

/// How a solution is worked out.
typedef SolutionOptions = ({
  /// How many half-moves the engine looks ahead for each move.
  int depth,

  /// At most how many answers of the other side it follows.
  int answers,

  /// After how many moves of the side to move it ends, if there is no mate before.
  int length,
});

const usualSolution = (depth: 18, answers: 1, length: 4);

/// Works out how a position is won, or held.
final solverProvider = Provider<Solver>(Solver._);

class Solver {
  Solver._(this._ref);

  final Ref _ref;

  /// With several answers to every move there can be very many positions. The first moves matter the most, so whatever
  /// comes after so many is left out.
  static const mostPositions = 250;

  /// An answer that is so much worse than the best one does not need a line of its own. That is a part of the winning
  /// chances.
  static const _muchWorse = 0.15;

  /// The best moves from the current position of [game], with the answers to them, added to it as variations. The game
  /// is opened where it was.
  ///
  /// Calls [onProgress] with how many positions it has looked at. Whoever completes [stop] gets what it has found until
  /// then, at once: for a single position, the engine can take many seconds. Throws an [EngineException] or a [MissingDownload] if there is no engine for it.
  Future<Game> solve(
    Game game,
    SolutionOptions options, {
    required void Function(int positions) onProgress,
    required Completer<void> stop,
  }) async {
    final side = game.position.turn;
    final listening = _ref.listen(engineProvider, (_, _) {});
    final first = _Place(game, 0);
    var waiting = [first];
    var count = 0;
    try {
      // All first moves come before any second one. So if it ends early, the lines are about as long as each other.
      while (waiting.isNotEmpty) {
        final next = <_Place>[];
        for (final place in waiting) {
          final isOwn = place.game.position.turn == side;
          if (count >= mostPositions || stop.isCompleted || place.game.status is GameOver) continue;
          // An answer to the last move would ask for another one.
          if (place.ownMoves >= options.length) continue;
          final moves = await _movesIn(place.game, options, isOwn: isOwn, stop: stop);
          if (stop.isCompleted) continue;
          onProgress(++count);
          for (final move in moves) {
            place.next.add(_Place(place.game.play(move), place.ownMoves + (isOwn ? 1 : 0)));
          }
          next.addAll(place.next);
        }
        waiting = next;
      }
    } finally {
      listening.close();
    }
    return _join(game, first);
  }

  Future<List<Move>> _movesIn(
    Game game,
    SolutionOptions options, {
    required bool isOwn,
    required Completer<void> stop,
  }) async {
    final task = EngineTask.analysis(
      EngineLimit(depth: options.depth, time: const Duration(seconds: 20)),
      start: game.start.position,
      moves: game.moves.map((node) => node.move),
      position: game.position,
      lines: isOwn ? 1 : options.answers,
    );
    while (!stop.isCompleted) {
      final engine = await _ref.read(engineProvider.future);
      if (stop.isCompleted) break;
      final evaluation = await engine.evaluate(task, until: stop.future);
      if (stop.isCompleted) break;
      if (evaluation != null) {
        double chances(EngineLine line) => game.position.turn == Side.white
            ? line.score.winningChances
            : 1 - line.score.winningChances;
        final best = chances(evaluation.best);
        return [
          for (final line in evaluation.lines)
            if (best - chances(line) < _muchWorse) line.moves.first,
        ];
      }
      // Something came in between.
      await Future.any([engine.whenFree(), stop.future]);
      await Future<void>.delayed(Duration.zero);
    }
    return const [];
  }

  /// Adds the moves after [first] to [game], the best before the others.
  static Game _join(Game game, _Place first) {
    final path = game.path;
    var joined = game;
    final unread = [...first.next.reversed];
    while (unread.isNotEmpty) {
      final place = unread.removeLast();
      joined = place.game.moves
          .skip(path.length)
          .fold(joined.goAlong(path), (joined, node) => joined.play(node.move));
      unread.addAll(place.next.reversed);
    }
    return joined.goAlong(path);
  }
}

/// A position on the way to the solution.
final class _Place {
  _Place(this.game, this.ownMoves);

  final Game game;

  /// How many moves the side has made that has to find the solution.
  final int ownMoves;

  /// The moves from here, the best first.
  final next = <_Place>[];
}
