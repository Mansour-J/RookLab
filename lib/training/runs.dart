import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/run_table.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';

/// Why a run is over.
enum RunEnd {
  /// Only with a clock.
  timeUp,

  /// Only in a streak, which a wrong move ends.
  mistake,

  /// There is nothing left that this run has not had.
  outOfPuzzles,

  /// The user wanted it.
  stopped,
}

/// How a puzzle of a run went.
typedef RunPuzzle = ({Puzzle puzzle, bool isSolved, Duration time});

/// What is known about the runs of one kind.
typedef RunRecord = ({
  /// The best score, or null before the first run.
  int? best,

  /// The score of a run that waits to be continued, or null if there is none.
  int? open,
});

final runsProvider = NotifierProvider<Runs, Map<RunKind, RunRecord>>(Runs.new);

/// Keeps every run of Puzzle Streak and Puzzle Storm. The state is what the user wants to know of them.
class Runs extends Notifier<Map<RunKind, RunRecord>> {
  RunTable get _table => RunTable(ref.read(databaseProvider));

  @override
  Map<RunKind, RunRecord> build() {
    ref.watch(restoredProvider);
    return _read();
  }

  Map<RunKind, RunRecord> _read() => {
    for (final kind in RunKind.values)
      kind: (best: _table.readBest(kind), open: _table.readOpen(kind)?.score),
  };

  /// Keeps [run]. This happens after every puzzle, so that no score gets lost if the app is closed.
  void save(RunRow run) {
    _table.save(run, now: ref.read(clockProvider)());
    state = _read();
  }

  RunRow? readOpen(RunKind kind) => _table.readOpen(kind);

  /// The score to beat for the run called [id].
  int? bestBefore(RunKind kind, String id) => _table.readBest(kind, except: id);
}
