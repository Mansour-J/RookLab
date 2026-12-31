import 'dart:convert';

import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/deleted_rows.dart';
import 'package:rooklab/storage/puzzle_file.dart';
import 'package:rooklab/storage/woodpecker_table.dart' show quarter;
import 'package:sqlite3/sqlite3.dart';

/// What can happen to a puzzle that comes back. The names are stored. Never change them.
enum SpacedEvent {
  /// There was a wrong move or a hint, or it took too long.
  missed,

  /// Solved, but it took a while.
  slow,
  solved,
  quick,

  /// The user has left it out.
  paused,
  resumed,

  /// The user wants to learn it anew. What was before does not count any more.
  restarted;

  /// Whether the user has tried to solve it.
  bool get isAnswer => index <= quick.index;

  bool get isSolved => isAnswer && this != missed;
}

/// In which order the puzzles that are due come. The names are stored. Never change them.
enum DueOrder { weakestFirst, shuffled, easiestFirst }

/// When new puzzles come. The names are stored. Never change them.
enum NewPlace { last, first, between }

/// How a set is trained.
///
/// It is stored as JSON. Something that is missing there, or that nobody knows, is as usual.
final class SpacedPlan {
  const SpacedPlan({
    this.atOnce = 50,
    this.inOneGo = 20,
    this.recall = 85,
    this.daysOff = const [],
    this.order = DueOrder.weakestFirst,
    this.newPlace = NewPlace.last,
    this.quick = 10,
    this.slow = 60,
    this.limit,
    this.longest,
    this.slips = 8,
    this.leavesOut = false,
  });

  factory SpacedPlan.parse(String text) {
    const usual = SpacedPlan();
    final json = _decode(text);
    int number(String name, int otherwise) => switch (json[name]) {
      final int number when number > 0 => number,
      _ => otherwise,
    };
    int? numberOrNull(String name) => number(name, 0) == 0 ? null : number(name, 0);
    return SpacedPlan(
      atOnce: number('atOnce', usual.atOnce),
      inOneGo: number('inOneGo', usual.inOneGo),
      recall: number('recall', usual.recall).clamp(70, 97),
      daysOff: switch (json['daysOff']) {
        final List<Object?> days => [
          for (var day = DateTime.monday; day <= DateTime.sunday; day++)
            if (days.contains(day)) day,
        ],
        _ => const [],
      },
      order: DueOrder.values.asNameMap()[json['order']] ?? usual.order,
      newPlace: NewPlace.values.asNameMap()[json['newPlace']] ?? usual.newPlace,
      quick: number('quick', usual.quick),
      slow: number('slow', usual.slow),
      limit: numberOrNull('limit'),
      longest: numberOrNull('longest'),
      slips: number('slips', usual.slips),
      leavesOut: json['leavesOut'] == true,
    );
  }

  static Map<String, Object?> _decode(String text) {
    try {
      return switch (jsonDecode(text)) {
        final Map<String, Object?> json => json,
        _ => const {},
      };
    } on FormatException {
      return const {};
    }
  }

  /// No new puzzle begins while so many are being learned.
  final int atOnce;

  /// How many puzzles there are in one training.
  final int inOneGo;

  /// How many of 100 puzzles the user still wants to know when they come back.
  final int recall;

  /// The days of the week on which nothing comes back, from 1 for Monday. At least one is not among them.
  final List<int> daysOff;

  final DueOrder order;
  final NewPlace newPlace;

  /// Up to how many seconds are quick.
  final int quick;

  /// More seconds than this are slow.
  final int slow;

  /// More seconds than this count as missed. Null if that never happens.
  final int? limit;

  /// The longest break in days. Null if there is none.
  final int? longest;

  /// How often a puzzle has to be forgotten to be one that keeps slipping.
  final int slips;

  /// Whether such a puzzle is left out.
  final bool leavesOut;

  SpacedPlan change({
    int? atOnce,
    int? inOneGo,
    int? recall,
    List<int>? daysOff,
    DueOrder? order,
    NewPlace? newPlace,
    int? quick,
    int? slow,
    (int?,)? limit,
    (int?,)? longest,
    int? slips,
    bool? leavesOut,
  }) => SpacedPlan(
    atOnce: atOnce ?? this.atOnce,
    inOneGo: inOneGo ?? this.inOneGo,
    recall: recall ?? this.recall,
    daysOff: daysOff ?? this.daysOff,
    order: order ?? this.order,
    newPlace: newPlace ?? this.newPlace,
    quick: quick ?? this.quick,
    slow: slow ?? this.slow,
    limit: limit == null ? this.limit : limit.$1,
    longest: longest == null ? this.longest : longest.$1,
    slips: slips ?? this.slips,
    leavesOut: leavesOut ?? this.leavesOut,
  );

  @override
  String toString() => jsonEncode({
    'atOnce': atOnce,
    'inOneGo': inOneGo,
    'recall': recall,
    'daysOff': daysOff,
    'order': order.name,
    'newPlace': newPlace.name,
    'quick': quick,
    'slow': slow,
    'limit': limit,
    'longest': longest,
    'slips': slips,
    'leavesOut': leavesOut,
  });

  @override
  bool operator ==(Object other) => other is SpacedPlan && '$other' == '$this';

  @override
  int get hashCode => toString().hashCode;
}

/// A set of puzzles of which each comes back when it is due.
typedef SpacedSetRow = ({
  String id,
  String name,

  /// What its puzzles are about, as Lichess calls it, separated by spaces. Null if they are mixed.
  String? themes,
  SpacedPlan plan,
});

/// Something that happened to a puzzle of a set.
typedef SpacedLogRow = ({
  String puzzle,
  SpacedEvent event,

  /// How long the user thought about it. Zero if they did not have to.
  Duration time,
  DateTime at,
});

/// The sets of puzzles that come back, and all that happened to them, in the database.
class SpacedTable {
  SpacedTable(this._database);

  final Database _database;

  /// The oldest first.
  List<SpacedSetRow> readSets() => [
    for (final row in _database.select(
      'SELECT id, name, themes, plan FROM spaced_sets WHERE NOT is_deleted ORDER BY added_at, rowid',
    ))
      (
        id: row['id'] as String,
        name: row['name'] as String,
        themes: row['themes'] as String?,
        plan: SpacedPlan.parse(row['plan'] as String),
      ),
  ];

  /// In their order.
  List<PuzzleRow> readPuzzles(String setId) => [
    for (final row in _database.select(
      'SELECT puzzle, rating, fen, moves, themes FROM spaced_puzzles WHERE set_id = ? ORDER BY place',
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
    for (final row in _database.select('SELECT DISTINCT puzzle FROM spaced_puzzles'))
      row['puzzle'] as String,
  };

  /// The oldest first.
  List<SpacedLogRow> readLog(String setId) {
    final events = SpacedEvent.values.asNameMap();
    return [
      for (final row in _database.select(
        'SELECT puzzle, event, time, done_at FROM spaced_log WHERE set_id = ? ORDER BY done_at, rowid',
        [setId],
      ))
        if (events[row['event']] case final event?)
          (
            puzzle: row['puzzle'] as String,
            event: event,
            time: Duration(milliseconds: row['time'] as int),
            at: DateTime.fromMillisecondsSinceEpoch(row['done_at'] as int),
          ),
    ];
  }

  /// When puzzles were done, also those of deleted sets, how many, and how many of them were solved. As exact as the
  /// days need it, for the same reason as in Woodpecker.
  List<({DateTime at, int count, int solved})> readTimes() => [
    for (final row in _database.select(
      "SELECT done_at / $quarter AS quarter, count(*) AS count, sum(event <> 'missed') AS solved FROM spaced_log "
      "WHERE event NOT IN ('paused', 'resumed', 'restarted') GROUP BY quarter",
    ))
      (
        at: DateTime.fromMillisecondsSinceEpoch((row['quarter'] as int) * quarter),
        count: row['count'] as int,
        solved: row['solved'] as int,
      ),
  ];

  /// Adds a set with its [puzzles].
  void add(SpacedSetRow row, List<PuzzleRow> puzzles, {required DateTime now}) =>
      _database.inTransaction(() {
        _database.execute(
          'INSERT INTO spaced_sets (id, name, themes, plan, added_at, changed_at) '
          'VALUES (?1, ?2, ?3, ?4, ?5, ?5)',
          [row.id, row.name, row.themes, '${row.plan}', now.millisecondsSinceEpoch],
        );
        final insert = _database.prepare(
          'INSERT INTO spaced_puzzles (set_id, place, puzzle, rating, fen, moves, themes) '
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

  void change(String id, {required String name, required SpacedPlan plan, required DateTime now}) =>
      _database.execute('UPDATE spaced_sets SET name = ?, plan = ?, changed_at = ? WHERE id = ?', [
        name,
        '$plan',
        now.millisecondsSinceEpoch,
        id,
      ]);

  void addEvent(String setId, SpacedLogRow row) => _database.execute(
    'INSERT OR IGNORE INTO spaced_log (set_id, puzzle, event, time, done_at) VALUES (?, ?, ?, ?, ?)',
    [setId, row.puzzle, row.event.name, row.time.inMilliseconds, row.at.millisecondsSinceEpoch],
  );

  /// Takes back something that the user did by mistake.
  void removeEvent(String setId, SpacedLogRow row) => _database.execute(
    'DELETE FROM spaced_log WHERE set_id = ? AND puzzle = ? AND event = ? AND done_at = ?',
    [setId, row.puzzle, row.event.name, row.at.millisecondsSinceEpoch],
  );

  /// Returns how to bring it back.
  ///
  /// Only the puzzles go. The rest stays, so that an older backup does not bring it back, and the days on which the
  /// user has trained still count.
  void Function() delete(String id, {required DateTime now}) {
    void mark({required bool isDeleted}) => _database.execute(
      'UPDATE spaced_sets SET is_deleted = ?, changed_at = ? WHERE id = ?',
      [isDeleted ? 1 : 0, now.millisecondsSinceEpoch, id],
    );
    return _database.inTransaction(() {
      mark(isDeleted: true);
      final restore = deleteRows(_database, 'spaced_puzzles', 'set_id = ?', [id]);
      return () => _database.inTransaction(() {
        restore();
        mark(isDeleted: false);
      });
    });
  }
}
