// The rules of Puzzle Streak, derived from Lichess Mobile (https://github.com/lichess-org/mobile):
// lib/src/model/puzzle/puzzle_streak.dart, puzzle_streak_controller.dart, puzzle_controller.dart and
// streak_storage.dart, at commit 272c59a.
//
// Copyright (c) 2022-2023 Lichess Mobile contributors
// Copyright (c) 2026 the RookLab contributors, who rewrote them as a value
//
// This is free software: you can redistribute it and/or modify it under the terms of the GNU General
// Public License as published by the Free Software Foundation, either version 3 of the License, or (at
// your option) any later version.
import 'dart:convert';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Move;
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/puzzle_ladder.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/runs.dart';

/// How hard the puzzles are. The app of Lichess gets them from the server, so this is from there:
/// `buckets` in modules/puzzle/src/main/PuzzleStreak.scala of https://github.com/lichess-org/lila, at
/// commit faafd1a. Each bucket has puzzles from around its rating, between the "path boundaries" that the
/// same file lists.
const streakSteps = <LadderStep>[
  (lowest: 1000, highest: 1100, count: 3),
  (lowest: 1100, highest: 1200, count: 4),
  (lowest: 1270, highest: 1340, count: 5),
  (lowest: 1410, highest: 1480, count: 6),
  (lowest: 1550, highest: 1620, count: 7),
  (lowest: 1690, highest: 1760, count: 8),
  (lowest: 1830, highest: 1900, count: 10),
  (lowest: 2000, highest: 2100, count: 13),
  (lowest: 2100, highest: 2200, count: 15),
  (lowest: 2200, highest: 2350, count: 17),
  (lowest: 2350, highest: 2500, count: 19),
  (lowest: 2500, highest: 2650, count: 21),
  (lowest: 2650, highest: 2800, count: 21),
];

/// A run of Puzzle Streak: ever harder puzzles until the first wrong move. There is no clock.
///
/// It never changes: every method returns another.
final class StreakRun {
  StreakRun(Puzzle puzzle)
    : this._(
        puzzle: puzzle,
        exercise: puzzle.start(),
        score: 0,
        moves: 0,
        highest: 0,
        hasSkipped: false,
        seen: {puzzle.id},
        end: null,
      );

  const StreakRun._({
    required this.puzzle,
    required this.exercise,
    required this.score,
    required this.moves,
    required this.highest,
    required this.hasSkipped,
    required this.seen,
    required this.end,
  });

  /// Understands what [toJson] writes. The puzzle that was open begins again. Throws an [Exception] or an
  /// [Error] for anything else.
  factory StreakRun.fromJson(String text) {
    switch (jsonDecode(text)) {
      case {
        'puzzle': final String line,
        'score': final int score,
        'moves': final int moves,
        'highest': final int highest,
        'hasSkipped': final bool hasSkipped,
        'seen': final List<Object?> seen,
      }:
        final puzzle = Puzzle.parse(line);
        return StreakRun._(
          puzzle: puzzle,
          exercise: puzzle.start(),
          score: score,
          moves: moves,
          highest: highest,
          hasSkipped: hasSkipped,
          seen: seen.whereType<String>().toSet(),
          end: null,
        );
      default:
        throw FormatException('Not a streak', text);
    }
  }

  final Puzzle puzzle;
  final Exercise exercise;

  /// How many puzzles were solved.
  final int score;

  /// The moves of the user, without the one that was skipped.
  final int moves;

  /// The highest rating among the solved puzzles, or 0.
  final int highest;

  /// Whether the user has let the app play a move. That is possible once in a run.
  final bool hasSkipped;

  /// The puzzles of this run, to have none of them twice.
  final Set<String> seen;

  /// Why the run is over, or null while it is not.
  final RunEnd? end;

  bool get hasBegun => moves > 0 || hasSkipped;

  bool get canSkip => end == null && !hasSkipped && exercise.isUsersTurn;

  /// The other side plays its move.
  StreakRun reply() =>
      end == null && exercise.isAnswerDue ? _copy(exercise: exercise.answer()) : this;

  /// The user plays [move]. If it is wrong, the run is over.
  StreakRun attempt(Move move) {
    if (end != null || !exercise.isUsersTurn) return this;
    final after = exercise.attempt(move);
    return after.wrong == null
        ? _advance(after, moves: moves + 1)
        : _copy(exercise: after, moves: moves + 1, end: RunEnd.mistake);
  }

  /// Plays the right move for the user. As on Lichess that is one move, not the rest of the puzzle.
  StreakRun skip() => canSkip
      ? _advance(exercise.attempt(exercise.solution.move), moves: moves, hasSkipped: true)
      : this;

  StreakRun _advance(Exercise after, {required int moves, bool? hasSkipped}) => _copy(
    exercise: after,
    moves: moves,
    hasSkipped: hasSkipped,
    score: score + (after.isDone ? 1 : 0),
    highest: after.isDone ? math.max(highest, puzzle.rating) : highest,
  );

  /// Goes on with [puzzle].
  StreakRun next(Puzzle puzzle) => end != null
      ? this
      : _copy(puzzle: puzzle, exercise: puzzle.start(), seen: {...seen, puzzle.id});

  /// Ends the run because there are no more puzzles.
  StreakRun finish() => end != null ? this : _copy(end: RunEnd.outOfPuzzles);

  /// To go on after the app was closed.
  String toJson() => jsonEncode({
    'puzzle': writePuzzle(puzzle),
    'score': score,
    'moves': moves,
    'highest': highest,
    'hasSkipped': hasSkipped,
    'seen': [...seen],
  });

  StreakRun _copy({
    Puzzle? puzzle,
    Exercise? exercise,
    int? score,
    int? moves,
    int? highest,
    bool? hasSkipped,
    Set<String>? seen,
    RunEnd? end,
  }) => StreakRun._(
    puzzle: puzzle ?? this.puzzle,
    exercise: exercise ?? this.exercise,
    score: score ?? this.score,
    moves: moves ?? this.moves,
    highest: highest ?? this.highest,
    hasSkipped: hasSkipped ?? this.hasSkipped,
    seen: seen ?? this.seen,
    end: end ?? this.end,
  );
}

/// A line that [Puzzle.parse] understands.
String writePuzzle(Puzzle puzzle) {
  final exercise = puzzle.start();
  return [
    puzzle.id,
    puzzle.rating,
    exercise.game.position.fen,
    exercise.line.map((move) => move.uci).join(' '),
    puzzle.themes.map((theme) => theme.name).join(' '),
  ].join(',');
}
