import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/deleted_rows.dart';
import 'package:rooklab/storage/puzzle_file.dart';
import 'package:sqlite3/sqlite3.dart';

/// A quarter of an hour, in milliseconds.
const quarter = 15 * 60 * 1000;

/// In which order the puzzles of a cycle come. The names are stored. Never change them.
enum CycleOrder {
  /// The easiest first, the same in every cycle.
  same,

  /// Another one in every cycle.
  shuffled,

  /// What was missed in the cycle before, and then what took the longest.
  hardestFirst,
}

/// What somebody wants to do with a set.
typedef WoodpeckerPlan = ({
  int cycles,

  /// How long a puzzle should take, in per cent of the time that it took in the cycle before. Null if that does not
  /// matter.
  int? goal,

  /// After how many days the next cycle begins.
  int breakDays,
  CycleOrder order,
});

/// A set of puzzles that is solved again and again.
typedef WoodpeckerSetRow = ({
  String id,
  String name,

  /// What its puzzles are about, as Lichess calls it, separated by spaces. Null if they are mixed.
  String? themes,
  WoodpeckerPlan plan,

  /// How many puzzles it has, and how hard they are.
  int size,
  int lowest,
  int highest,
});

/// How it went once through a set, or on the way.
typedef CycleRow = ({
  String setId,
  int number,
  int solved,
  int missed,

  /// How long all of its puzzles took together.
  Duration time,
  DateTime startedAt,

  /// When its last puzzle was done.
  DateTime lastAt,

  /// Whether the user has ended it before all puzzles were done.
  bool isEnded,
});

/// How a puzzle went in a cycle.
typedef CycleAttemptRow = ({int cycle, String puzzle, bool isSolved, Duration time});

/// The sets of puzzles for Woodpecker in the database, and how each cycle went.
class WoodpeckerTable {
  WoodpeckerTable(this._database);

  final Database _database;

  /// The oldest first.
  List<WoodpeckerSetRow> readSets() => [
    for (final row in _database.select(
      'SELECT id, name, theme, cycles, goal, break_days, cycle_order, '
      'count(puzzle) AS size, ifnull(min(rating), 0) AS lowest, ifnull(max(rating), 0) AS highest '
      'FROM woodpecker_sets AS sets LEFT JOIN woodpecker_puzzles ON set_id = id '
      'WHERE NOT is_deleted GROUP BY id ORDER BY added_at, sets.rowid',
    ))
      (
        id: row['id'] as String,
        name: row['name'] as String,
        themes: row['theme'] as String?,
        plan: (
          cycles: row['cycles'] as int,
          goal: row['goal'] as int?,
          breakDays: row['break_days'] as int,
          order: CycleOrder.values.asNameMap()[row['cycle_order']] ?? CycleOrder.same,
        ),
        size: row['size'] as int,
        lowest: row['lowest'] as int,
        highest: row['highest'] as int,
      ),
  ];

  /// The cycles of all sets that are there, those of a set in their order.
  List<CycleRow> readCycles() => [
    for (final row in _database.select(
      'SELECT set_id, number, started_at, ended_at, count(*) AS done, sum(is_solved) AS solved, '
      'sum(time) AS time, max(done_at) AS last_at '
      'FROM woodpecker_cycles JOIN woodpecker_attempts USING (set_id, number) '
      'WHERE set_id IN (SELECT id FROM woodpecker_sets WHERE NOT is_deleted) '
      'GROUP BY set_id, number ORDER BY set_id, number',
    ))
      (
        setId: row['set_id'] as String,
        number: row['number'] as int,
        solved: row['solved'] as int,
        missed: (row['done'] as int) - (row['solved'] as int),
        time: Duration(milliseconds: row['time'] as int),
        startedAt: DateTime.fromMillisecondsSinceEpoch(row['started_at'] as int),
        lastAt: DateTime.fromMillisecondsSinceEpoch(row['last_at'] as int),
        isEnded: row['ended_at'] != null,
      ),
  ];

  /// In their order.
  List<PuzzleRow> readPuzzles(String setId) => [
    for (final row in _database.select(
      'SELECT puzzle, rating, fen, moves, themes FROM woodpecker_puzzles WHERE set_id = ? ORDER BY place',
      [setId],
    ))
      (
        id: row['puzzle'] as String,
        rating: row['rating'] as int,
        fen: row['fen'] as String,
        moves: row['moves'] as String,
        themes: (row['themes'] as String).split(' '),
      ),
  ];

  /// The names of all puzzles in any set.
  Set<String> readNames() => {
    for (final row in _database.select('SELECT DISTINCT puzzle FROM woodpecker_puzzles'))
      row['puzzle'] as String,
  };

  /// The first cycle comes first.
  List<CycleAttemptRow> readAttempts(String setId) => [
    for (final row in _database.select(
      'SELECT number, puzzle, is_solved, time FROM woodpecker_attempts WHERE set_id = ? ORDER BY number',
      [setId],
    ))
      (
        cycle: row['number'] as int,
        puzzle: row['puzzle'] as String,
        isSolved: row['is_solved'] == 1,
        time: Duration(milliseconds: row['time'] as int),
      ),
  ];

  /// When puzzles were done, also those of deleted sets, how many, and how many of them were solved.
  ///
  /// There can be tens of thousands. Whoever asks wants to know the days, and those begin at a quarter of an hour
  /// everywhere in the world, so that is as exact as it has to be.
  List<({DateTime at, int count, int solved})> readTimes() => [
    for (final row in _database.select(
      'SELECT done_at / $quarter AS quarter, count(*) AS count, sum(is_solved) AS solved '
      'FROM woodpecker_attempts GROUP BY quarter',
    ))
      (
        at: DateTime.fromMillisecondsSinceEpoch((row['quarter'] as int) * quarter),
        count: row['count'] as int,
        solved: row['solved'] as int,
      ),
  ];

  /// Adds a set with its [puzzles]. How many they are, and how hard, follows from them.
  void add(WoodpeckerSetRow row, List<PuzzleRow> puzzles, {required DateTime now}) =>
      _database.inTransaction(() {
        _database.execute(
          'INSERT INTO woodpecker_sets (id, name, theme, cycles, goal, break_days, cycle_order, added_at, '
          'changed_at) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?8)',
          [
            row.id,
            row.name,
            row.themes,
            row.plan.cycles,
            row.plan.goal,
            row.plan.breakDays,
            row.plan.order.name,
            now.millisecondsSinceEpoch,
          ],
        );
        final insert = _database.prepare(
          'INSERT INTO woodpecker_puzzles (set_id, place, puzzle, rating, fen, moves, themes) '
          'VALUES (?, ?, ?, ?, ?, ?, ?)',
        );
        for (final (place, puzzle) in puzzles.indexed) {
          insert.execute([
            row.id,
            place,
            puzzle.id,
            puzzle.rating,
            puzzle.fen,
            puzzle.moves,
            puzzle.themes.join(' '),
          ]);
        }
        insert.close();
      });

  void change(
    String id, {
    required String name,
    required WoodpeckerPlan plan,
    required DateTime now,
  }) => _database.execute(
    'UPDATE woodpecker_sets SET name = ?, cycles = ?, goal = ?, break_days = ?, cycle_order = ?, '
    'changed_at = ? WHERE id = ?',
    [name, plan.cycles, plan.goal, plan.breakDays, plan.order.name, now.millisecondsSinceEpoch, id],
  );

  /// Remembers how a puzzle went. The cycle begins with its first one, at [startedAt]. Does nothing if the puzzle was
  /// done in this cycle before.
  void addAttempt(
    String setId,
    CycleAttemptRow attempt, {
    required DateTime startedAt,
    required DateTime now,
  }) => _database.inTransaction(() {
    _database
      ..execute(
        'INSERT OR IGNORE INTO woodpecker_cycles (set_id, number, started_at) VALUES (?, ?, ?)',
        [setId, attempt.cycle, startedAt.millisecondsSinceEpoch],
      )
      ..execute(
        'INSERT OR IGNORE INTO woodpecker_attempts (set_id, number, puzzle, is_solved, time, done_at) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        [
          setId,
          attempt.cycle,
          attempt.puzzle,
          attempt.isSolved ? 1 : 0,
          attempt.time.inMilliseconds,
          now.millisecondsSinceEpoch,
        ],
      );
  });

  /// Ends a cycle before all of its puzzles are done.
  void endCycle(String setId, int number, {required DateTime now}) => _database.execute(
    'UPDATE woodpecker_cycles SET ended_at = ? WHERE set_id = ? AND number = ?',
    [now.millisecondsSinceEpoch, setId, number],
  );

  /// Returns how to bring it back.
  ///
  /// Only the puzzles go. The rest stays, so that an older backup does not bring it back, and the days on which the
  /// user has trained still count.
  void Function() delete(String id, {required DateTime now}) {
    void mark({required bool isDeleted}) => _database.execute(
      'UPDATE woodpecker_sets SET is_deleted = ?, changed_at = ? WHERE id = ?',
      [isDeleted ? 1 : 0, now.millisecondsSinceEpoch, id],
    );
    return _database.inTransaction(() {
      mark(isDeleted: true);
      final restore = deleteRows(_database, 'woodpecker_puzzles', 'set_id = ?', [id]);
      return () => _database.inTransaction(() {
        restore();
        mark(isDeleted: false);
      });
    });
  }
}
