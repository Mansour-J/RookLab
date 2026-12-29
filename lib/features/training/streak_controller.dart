import 'dart:async';

import 'package:dartchess/dartchess.dart' show Move;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/features/training/puzzle_screen.dart' show puzzleRandomProvider;
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:rooklab/storage/run_table.dart';
import 'package:rooklab/training/puzzle_ladder.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/runs.dart';
import 'package:rooklab/training/streak.dart';
import 'package:rooklab/training/training.dart';

/// The run is null while the first puzzles are being read, and also if there are none.
typedef StreakState = ({StreakRun? run, bool isLoading});

/// Lives as long as the app, and goes on with a run from before it was closed.
final streakProvider = NotifierProvider<StreakController, StreakState>(StreakController.new);

class StreakController extends Notifier<StreakState> {
  late PuzzleLadder _ladder;
  late String _id;
  late DateTime _startedAt;

  /// The puzzle after the current one, once that is solved.
  Future<Puzzle?>? _next;

  /// Whether the user has left the result of the run behind. Then the next visit begins another.
  bool isLeft = false;

  /// The score that this run has to beat.
  int? get bestBefore => ref.read(runsProvider.notifier).bestBefore(RunKind.streak, _id);

  @override
  StreakState build() {
    unawaited(_begin());
    return (run: null, isLoading: true);
  }

  void again() {
    isLeft = false;
    state = (run: null, isLoading: true);
    unawaited(_begin());
  }

  Future<void> _begin() async {
    final open = _readOpen();
    if (open == null) {
      _id = newId();
      _startedAt = ref.read(clockProvider)();
    }
    _ladder = PuzzleLadder(
      ref.read(puzzleSourceProvider),
      steps: streakSteps,
      random: ref.read(puzzleRandomProvider),
      climbed: open == null ? 0 : open.score + 1,
      seen: open?.seen ?? const {},
    );
    StreakRun? run = open;
    if (run == null) {
      final first = await _ladder.next();
      if (first != null) run = StreakRun(first);
    } else {
      // Not at once, because a provider cannot change while it is being built.
      await Future<void>.value();
    }
    if (ref.mounted) state = (run: run, isLoading: false);
  }

  /// The run that was not over when the app was closed.
  StreakRun? _readOpen() {
    final runs = ref.read(runsProvider.notifier);
    final row = runs.readOpen(RunKind.streak);
    if (row == null) return null;
    try {
      final run = StreakRun.fromJson(row.open!);
      _id = row.id;
      _startedAt = row.startedAt;
      return run;
    } on Object catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while reading a streak');
      return null;
    }
  }

  void _save(StreakRun run) => ref.read(runsProvider.notifier).save((
    id: _id,
    kind: RunKind.streak,
    score: run.score,
    highest: run.highest,
    moves: run.moves,
    errors: run.end == RunEnd.mistake ? 1 : 0,
    bestCombo: null,
    time: null,
    startedAt: _startedAt,
    open: run.end == null ? run.toJson() : null,
  ));

  void _change(StreakRun run) {
    if ((state.run?.end, run.end) case (null, final end?)) {
      ref.read(countProvider)(Event.runFinish(RunKind.streak, score: run.score, end: end));
    }
    state = (run: run, isLoading: false);
  }

  /// The other side plays its move.
  void reply() => _change(state.run!.reply());

  void attempt(Move move) => _advance(state.run!.attempt(move));

  void skip() => _advance(state.run!.skip());

  void _advance(StreakRun run) {
    if (identical(run, state.run)) return;
    _change(run);
    if (run.end != null) {
      _save(run);
      ref.read(signalsProvider).give(Signal.wrong);
    } else if (run.exercise.isDone) {
      ref.read(signalsProvider).give(Signal.solved);
      _next = _ladder.next().then((puzzle) {
        // Already now, because the app may be closed at any time.
        if (ref.mounted) _save(puzzle == null ? run.finish() : run.next(puzzle));
        return puzzle;
      });
    } else if (run.hasSkipped) {
      // Nobody gets a second one by closing the app.
      _save(run);
    }
  }

  /// Goes on to the next puzzle when the current one is solved.
  Future<void> next() async {
    final run = state.run!;
    if (run.end != null || !run.exercise.isDone) return;
    final puzzle = await _next;
    if (!ref.mounted || !identical(state.run, run)) return;
    _change(puzzle == null ? run.finish() : run.next(puzzle));
  }
}
