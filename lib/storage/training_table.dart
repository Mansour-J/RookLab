import 'package:rooklab/storage/deleted_rows.dart';
import 'package:sqlite3/sqlite3.dart';

/// What can be trained. The names are stored. Never change them.
enum TrainingKind { puzzle, mistake, opening, trap, ownPuzzle, repertoire }

/// Something that comes back until the user knows it.
typedef ReviewRow = ({
  /// What it is about: a move number for a mistake, the moves of an opening, the name of a trap, or
  /// the side and the position in a repertoire.
  String item,

  /// The game that a mistake is from.
  String? gameId,

  /// How often in a row it went well.
  int level,

  /// Null when the user knows it.
  DateTime? dueAt,
});

/// Something that the user did.
typedef AttemptRow = ({
  TrainingKind kind,
  String item,
  bool isSolved,
  int? rating,
  DateTime doneAt,
});

/// What the user trains, and how that went, in the database.
class TrainingTable {
  TrainingTable(this._database);

  final Database _database;

  /// Those that are due come first, the longest waiting at the front.
  List<ReviewRow> readReviews(TrainingKind kind) => [
    for (final row in _database.select(
      'SELECT item, game_id, level, due_at FROM reviews '
      // A game that was deleted can come back, and its mistakes with it.
      'WHERE kind = ? AND (game_id IS NULL OR game_id IN (SELECT id FROM games)) '
      'ORDER BY due_at IS NULL, due_at, added_at, rowid',
      [kind.name],
    ))
      (
        item: row['item'] as String,
        gameId: row['game_id'] as String?,
        level: row['level'] as int,
        dueAt: _time(row['due_at'] as int?),
      ),
  ];

  /// Does nothing if it is there already.
  void addReview(
    TrainingKind kind,
    String item, {
    String? gameId,
    required String id,
    required DateTime now,
  }) => _database.execute(
    'INSERT INTO reviews (id, kind, item, game_id, level, due_at, added_at, changed_at) '
    'VALUES (?1, ?2, ?3, ?4, 0, ?5, ?5, ?5) ON CONFLICT DO NOTHING',
    [id, kind.name, item, gameId, now.millisecondsSinceEpoch],
  );

  void updateReview(TrainingKind kind, ReviewRow review, {required DateTime now}) =>
      _database.execute(
        'UPDATE reviews SET level = ?, due_at = ?, changed_at = ? '
        'WHERE kind = ? AND item = ? AND game_id IS ?',
        [
          review.level,
          review.dueAt?.millisecondsSinceEpoch,
          now.millisecondsSinceEpoch,
          kind.name,
          review.item,
          review.gameId,
        ],
      );

  /// Returns how to bring it back, with what the user has learnt.
  void Function() removeReview(TrainingKind kind, String item, {String? gameId}) => deleteRows(
    _database,
    'reviews',
    'kind = ? AND item = ? AND game_id IS ?',
    [kind.name, item, gameId],
  );

  /// The analysed games whose mistakes have not been taken over since they last changed.
  List<String> readNewGames() => [
    for (final row in _database.select(
      'SELECT id FROM games WHERE analysis IS NOT NULL AND NOT mistakes_taken',
    ))
      row['id'] as String,
  ];

  void markGame(String id) =>
      _database.execute('UPDATE games SET mistakes_taken = 1 WHERE id = ?', [id]);

  /// The moves of a game that are being trained, by their number.
  List<String> readMistakesOf(String gameId) => [
    for (final row in _database.select('SELECT item FROM reviews WHERE game_id = ?', [gameId]))
      row['item'] as String,
  ];

  /// The [themes] are the names of what a puzzle was about, separated by spaces.
  void addAttempt(AttemptRow attempt, {required String id, String? themes}) => _database.execute(
    'INSERT INTO attempts (id, kind, item, is_solved, rating, done_at, themes) '
    'VALUES (?, ?, ?, ?, ?, ?, ?)',
    [
      id,
      attempt.kind.name,
      attempt.item,
      attempt.isSolved ? 1 : 0,
      attempt.rating,
      attempt.doneAt.millisecondsSinceEpoch,
      themes,
    ],
  );

  /// What the puzzles that the user has done were about, by their names. Without those that were done
  /// before this was stored.
  Map<String, String> readThemes() => {
    for (final row in _database.select(
      'SELECT item, themes FROM attempts WHERE kind = ? AND themes IS NOT NULL',
      [TrainingKind.puzzle.name],
    ))
      row['item'] as String: row['themes'] as String,
  };

  /// Everything that the user did, the oldest first.
  List<AttemptRow> readAttempts() => [
    for (final row in _database.select(
      'SELECT kind, item, is_solved, rating, done_at FROM attempts ORDER BY done_at, rowid',
    ))
      (
        kind: TrainingKind.values.byName(row['kind'] as String),
        item: row['item'] as String,
        isSolved: row['is_solved'] == 1,
        rating: row['rating'] as int?,
        doneAt: _time(row['done_at'] as int)!,
      ),
  ];

  static DateTime? _time(int? milliseconds) =>
      milliseconds == null ? null : DateTime.fromMillisecondsSinceEpoch(milliseconds);
}
