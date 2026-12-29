import 'dart:async';

import 'package:dartchess/dartchess.dart' show Move, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/features/training/puzzle_screen.dart' show puzzleRandomProvider;
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/run_table.dart';
import 'package:rooklab/training/puzzle_ladder.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/runs.dart';
import 'package:rooklab/training/storm.dart';
import 'package:rooklab/training/training.dart';

/// The run is null while the first puzzles are being read, and also if there are none.
typedef StormState = ({StormRun? run, bool isLoading});

/// Lives as long as the app, so that a run goes on when the user looks at another screen. Its clock does
/// not stop for that.
final stormProvider = NotifierProvider<StormController, StormState>(StormController.new);

class StormController extends Notifier<StormState> {
  late PuzzleLadder _ladder;
  late String _id;

  /// Whether the user has left the result of the run behind. Then the next visit begins another.
  bool isLeft = false;

  DateTime get _now => ref.read(clockProvider)();

  /// The score that this run has to beat.
  int? get bestBefore => ref.read(runsProvider.notifier).bestBefore(RunKind.storm, _id);

  @override
  StormState build() {
    unawaited(_begin());
    return (run: null, isLoading: true);
  }

  void again() {
    isLeft = false;
    state = (run: null, isLoading: true);
    unawaited(_begin());
  }

  Future<void> _begin() async {
    _id = newId();
    final random = ref.read(puzzleRandomProvider);
    final side = random.nextBool() ? Side.white : Side.black;
    // A small collection may have puzzles for one side only.
    for (final side in [side, side.opposite]) {
      _ladder = PuzzleLadder(
        ref.read(puzzleSourceProvider),
        steps: stormSteps,
        random: random,
        side: side,
      );
      final puzzle = await _ladder.next();
      if (!ref.mounted) return;
      if (puzzle != null) {
        state = (run: StormRun(puzzle), isLoading: false);
        return;
      }
    }
    state = (run: null, isLoading: false);
  }

  void _change(StormRun run) {
    final before = state.run!;
    if (identical(run, before)) return;
    state = (run: run, isLoading: false);
    final hasEnded = run.end != null && before.end == null;
    // After every puzzle, because the app may be closed at any time.
    if (hasEnded || run.results.length > before.results.length) _save(run);
    if (hasEnded) {
      final isBest = run.score > (bestBefore ?? 0);
      ref.read(signalsProvider).give(isBest ? Signal.gameWon : Signal.gameDrawn);
      ref.read(countProvider)(Event.runFinish(RunKind.storm, score: run.score, end: run.end!));
    }
  }

  void _save(StormRun run) => ref.read(runsProvider.notifier).save((
    id: _id,
    kind: RunKind.storm,
    score: run.score,
    highest: run.highest,
    moves: run.moves,
    errors: run.errors,
    bestCombo: run.bestCombo,
    time: run.end == null ? _now.difference(run.startedAt!) : run.time,
    startedAt: run.startedAt!,
    open: null,
  ));

  /// The other side plays its move.
  void reply() => _change(state.run!.reply());

  /// Ends the run if its time is up.
  void tick() {
    if (state.run case final run?) _change(run.tick(_now));
  }

  void stop() => _change(state.run!.stop(RunEnd.stopped, _now));

  Future<void> attempt(Move move) async {
    final run = state.run!.attempt(move, _now);
    _change(run);
    if (run.end != null || !run.isPuzzleOver) return;
    ref.read(signalsProvider).give(run.exercise.wrong == null ? Signal.solved : Signal.wrong);
    final puzzle = await _ladder.next();
    // The time may have run out, or another run may have begun.
    if (!ref.mounted || !identical(state.run, run)) return;
    _change(puzzle == null ? run.stop(RunEnd.outOfPuzzles, _now) : run.next(puzzle, _now));
  }
}
