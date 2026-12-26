// The rules of Puzzle Storm, derived from Lichess Mobile (https://github.com/lichess-org/mobile):
// lib/src/model/puzzle/storm_controller.dart and lib/src/model/puzzle/storm.dart, at commit 272c59a.
//
// Copyright (c) 2022-2023 Lichess Mobile contributors
// Copyright (c) 2026 the RookLab contributors, who rewrote them as a value without timers
//
// This is free software: you can redistribute it and/or modify it under the terms of the GNU General
// Public License as published by the Free Software Foundation, either version 3 of the License, or (at
// your option) any later version.
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Move, Side;
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/puzzle_ladder.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/runs.dart';

/// `startTime` in storm_controller.dart.
const stormTime = Duration(minutes: 3);

/// `malus` in storm_controller.dart.
const stormPenalty = Duration(seconds: 10);

/// `moveDelay` in storm_controller.dart: how long the other side waits before it moves.
const stormReplyDelay = Duration(milliseconds: 200);

/// How long it waits before the very first move, so that the user can look at the board.
const stormFirstDelay = Duration(seconds: 1);

/// How hard the puzzles are. The app of Lichess gets them from the server, so this is from there:
/// `ratingBuckets` in modules/storm/src/main/StormSelector.scala of https://github.com/lichess-org/lila,
/// at commit faafd1a. Each bucket has puzzles from around its rating, between the "path boundaries" that
/// the same file lists.
const stormSteps = <LadderStep>[
  (lowest: 1000, highest: 1100, count: 7),
  (lowest: 1100, highest: 1200, count: 7),
  (lowest: 1270, highest: 1340, count: 8),
  (lowest: 1410, highest: 1480, count: 9),
  (lowest: 1550, highest: 1620, count: 10),
  (lowest: 1690, highest: 1760, count: 11),
  (lowest: 1830, highest: 1900, count: 13),
  (lowest: 2000, highest: 2100, count: 15),
  (lowest: 2100, highest: 2200, count: 17),
  (lowest: 2200, highest: 2350, count: 19),
  (lowest: 2350, highest: 2500, count: 21),
];

/// Right moves in a row fill a bar. Whenever it is full there is more time, and the next bar is longer.
///
/// This is `StormCombo` in storm_controller.dart.
abstract final class StormCombo {
  /// `levelsAndBonus`: after how many moves how many seconds are added.
  static const levels = [
    (moves: 5, seconds: 3),
    (moves: 12, seconds: 5),
    (moves: 20, seconds: 7),
    (moves: 30, seconds: 10),
  ];

  /// After the last level, the same bonus comes again after as many moves as led from the third level to
  /// the last.
  static final int _repeat = levels.last.moves - levels[levels.length - 2].moves;

  /// The time to add when the [combo] has just been reached, if any.
  static Duration? bonusAt(int combo) {
    for (final (:moves, :seconds) in levels) {
      if (combo == moves) return Duration(seconds: seconds);
    }
    final beyond = combo - levels.last.moves;
    return beyond > 0 && beyond % _repeat == 0 ? Duration(seconds: levels.last.seconds) : null;
  }

  /// How full the bar is, from 0 to 1.
  static double progressOf(int combo) {
    var from = 0;
    for (final (:moves, seconds: _) in levels) {
      if (combo < moves) return (combo - from) / (moves - from);
      from = moves;
    }
    return (combo - from) % _repeat / _repeat;
  }

  /// The seconds that a full bar brings.
  static int nextBonus(int combo) {
    for (final (:moves, :seconds) in levels) {
      if (combo < moves) return seconds;
    }
    return levels.last.seconds;
  }
}

/// A run of Puzzle Storm: as many puzzles as possible before the time is up.
///
/// It never changes: every method returns another. It has no timer either. It knows when the time is up,
/// so whoever looks at it later sees the right time, also if the app was hidden meanwhile.
final class StormRun {
  StormRun(this.puzzle)
    : exercise = puzzle.start(),
      moves = 0,
      errors = 0,
      combo = 0,
      bestCombo = 0,
      startedAt = null,
      _deadline = null,
      _since = null,
      clockChange = null,
      results = const [],
      end = null,
      endedAt = null;

  const StormRun._({
    required this.puzzle,
    required this.exercise,
    required this.moves,
    required this.errors,
    required this.combo,
    required this.bestCombo,
    required this.startedAt,
    required this._deadline,
    required this._since,
    required this.clockChange,
    required this.results,
    required this.end,
    required this.endedAt,
  });

  final Puzzle puzzle;
  final Exercise exercise;

  /// The moves of the user, right or wrong.
  final int moves;
  final int errors;

  /// How many moves in a row were right.
  final int combo;
  final int bestCombo;

  /// When the user made the first move. The clock does not run before that.
  final DateTime? startedAt;

  /// When the time is up.
  final DateTime? _deadline;

  /// Since when the user has had this [puzzle].
  final DateTime? _since;

  /// What the last move of the user did to the clock, if anything.
  final Duration? clockChange;

  /// The puzzles that are over, in order.
  final List<RunPuzzle> results;

  /// Why the run is over, or null while it is not.
  final RunEnd? end;
  final DateTime? endedAt;

  bool get isRunning => startedAt != null && end == null;

  /// The side of the user, the same in all puzzles.
  Side get side => exercise.side;

  /// Whether the next puzzle has to come.
  bool get isPuzzleOver => exercise.isDone || exercise.wrong != null;

  int get score => results.where((it) => it.isSolved).length;

  /// The highest rating among the solved puzzles, or 0.
  int get highest => results.fold(0, (a, it) => it.isSolved ? math.max(a, it.puzzle.rating) : a);

  /// The share of the moves that were right.
  double get accuracy => moves == 0 ? 0 : (moves - errors) / moves;

  /// How long the run took.
  Duration get time => switch ((startedAt, endedAt)) {
    (final from?, final to?) => to.difference(from),
    _ => Duration.zero,
  };

  Duration get timePerMove => moves == 0 ? Duration.zero : time ~/ moves;
  Duration get timePerPuzzle => results.isEmpty ? Duration.zero : time ~/ results.length;

  /// Solved, but in more than one and a half times as long as usual. `_getStats` in
  /// storm_controller.dart has this limit.
  bool isSlow(RunPuzzle result) => result.isSolved && result.time > timePerPuzzle * 1.5;

  Duration timeLeft(DateTime now) {
    final deadline = _deadline;
    if (deadline == null) return stormTime;
    final left = deadline.difference(endedAt ?? now);
    // The clock of the device may have been set back.
    if (left.isNegative) return Duration.zero;
    return left;
  }

  /// The other side plays its move.
  StormRun reply() =>
      end == null && exercise.isAnswerDue ? _copy(exercise: exercise.answer()) : this;

  /// The user plays [move]. This starts the clock. Too late is too late: then the move does not count.
  StormRun attempt(Move move, DateTime now) {
    if (end != null || !exercise.isUsersTurn) return this;
    if (isRunning && timeLeft(now) == Duration.zero) return tick(now);
    final after = exercise.attempt(move);
    final isWrong = after.wrong != null;
    final combo = isWrong ? 0 : this.combo + 1;
    final change = isWrong ? -stormPenalty : StormCombo.bonusAt(combo);
    final run = StormRun._(
      puzzle: puzzle,
      exercise: after,
      moves: moves + 1,
      errors: errors + (isWrong ? 1 : 0),
      combo: combo,
      bestCombo: math.max(bestCombo, combo),
      startedAt: startedAt ?? now,
      deadline: (_deadline ?? now.add(stormTime)).add(change ?? Duration.zero),
      since: _since ?? now,
      clockChange: change,
      results: [
        ...results,
        if (isWrong || after.isDone)
          (puzzle: puzzle, isSolved: !isWrong, time: now.difference(_since ?? now)),
      ],
      end: null,
      endedAt: null,
    );
    return run.timeLeft(now) == Duration.zero ? run._finish(RunEnd.timeUp, now) : run;
  }

  /// Goes on with [puzzle].
  StormRun next(Puzzle puzzle, DateTime now) => end != null
      ? this
      : _copy(puzzle: puzzle, exercise: puzzle.start(), since: startedAt == null ? null : now);

  /// Ends the run if its time is up.
  StormRun tick(DateTime now) => isRunning && timeLeft(now) == Duration.zero
      // Nobody may have looked for a while.
      ? _finish(RunEnd.timeUp, _deadline!)
      : this;

  /// Ends the run for another reason.
  StormRun stop(RunEnd end, DateTime now) {
    final run = tick(now);
    return run.isRunning ? run._finish(end, now) : run;
  }

  /// As on Lichess, a puzzle that was not finished counts as not solved, though not as an error.
  StormRun _finish(RunEnd end, DateTime at) => _copy(
    results: [
      ...results,
      if (!isPuzzleOver) (puzzle: puzzle, isSolved: false, time: at.difference(_since!)),
    ],
    end: end,
    endedAt: at,
  );

  StormRun _copy({
    Puzzle? puzzle,
    Exercise? exercise,
    DateTime? since,
    List<RunPuzzle>? results,
    RunEnd? end,
    DateTime? endedAt,
  }) => StormRun._(
    puzzle: puzzle ?? this.puzzle,
    exercise: exercise ?? this.exercise,
    moves: moves,
    errors: errors,
    combo: combo,
    bestCombo: bestCombo,
    startedAt: startedAt,
    deadline: _deadline,
    since: since ?? _since,
    clockChange: clockChange,
    results: results ?? this.results,
    end: end ?? this.end,
    endedAt: endedAt ?? this.endedAt,
  );
}
