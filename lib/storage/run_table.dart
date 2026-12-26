import 'package:sqlite3/sqlite3.dart';

/// The ways to solve puzzles for a score. The names are stored. Never change them.
enum RunKind { streak, storm }

/// How a run went, also one that is not over yet.
typedef RunRow = ({
  String id,
  RunKind kind,

  /// How many puzzles were solved.
  int score,

  /// The highest rating among them, or 0.
  int highest,
  int moves,
  int errors,

  /// The most moves in a row that were right. Null for a streak, where that says nothing new.
  int? bestCombo,

  /// Null where there is no clock.
  Duration? time,
  DateTime startedAt,

  /// What it takes to go on with this run after the app was closed. Null when it is over.
  String? open,
});

/// The runs of Puzzle Streak and Puzzle Storm in the database.
class RunTable {
  RunTable(this._database);

  final Database _database;

  /// Adds the run, or replaces what was kept of it.
  void save(RunRow run, {required DateTime now}) => _database.execute(
    'INSERT OR REPLACE INTO runs '
    '(id, kind, score, highest, moves, errors, best_combo, time, started_at, changed_at, open) '
    'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    [
      run.id,
      run.kind.name,
      run.score,
      run.highest,
      run.moves,
      run.errors,
      run.bestCombo,
      run.time?.inMilliseconds,
      run.startedAt.millisecondsSinceEpoch,
      now.millisecondsSinceEpoch,
      run.open,
    ],
  );

  /// The best score, without the run called [except]. Null if there is no other.
  int? readBest(RunKind kind, {String? except}) =>
      _database.select('SELECT max(score) AS best FROM runs WHERE kind = ? AND id IS NOT ?', [
            kind.name,
            except,
          ]).single['best']
          as int?;

  /// The run to go on with, if there is one.
  RunRow? readOpen(RunKind kind) {
    final row = _database.select(
      'SELECT * FROM runs WHERE kind = ? AND open IS NOT NULL ORDER BY changed_at DESC LIMIT 1',
      [kind.name],
    ).firstOrNull;
    if (row == null) return null;
    final time = row['time'] as int?;
    return (
      id: row['id'] as String,
      kind: kind,
      score: row['score'] as int,
      highest: row['highest'] as int,
      moves: row['moves'] as int,
      errors: row['errors'] as int,
      bestCombo: row['best_combo'] as int?,
      time: time == null ? null : Duration(milliseconds: time),
      startedAt: DateTime.fromMillisecondsSinceEpoch(row['started_at'] as int),
      open: row['open'] as String,
    );
  }
}
