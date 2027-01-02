import 'package:sqlite3/sqlite3.dart';

/// Something that the user keeps to study.
typedef StudyRow = ({
  String id,

  /// Null if it has not been put anywhere yet.
  String? folder,
  String name,

  /// `white` or `black`.
  String side,

  /// The moves, with all variations. They say where they begin.
  String pgn,

  /// One in each line.
  String tags,

  /// What is asked when it is trained. Null if it is not.
  String? cards,
  String? goal,
  DateTime addedAt,
  DateTime? openedAt,
});

/// A folder can be in another one.
typedef FolderRow = ({String id, String? parent, String name});

/// What can happen to a card of a study. The names are stored. Never change them.
enum CardEvent {
  missed,
  solved,

  /// The user wants to learn it anew. What was before does not count any more.
  restarted,
}

typedef StudyLogRow = ({String study, String card, CardEvent event, DateTime at});

class StudyTable {
  StudyTable(this._database);

  final Database _database;

  /// The oldest first.
  List<StudyRow> readAll() => [
    for (final row in _database.select(
      'SELECT id, folder_id, name, side, pgn, tags, cards, goal, added_at, opened_at '
      'FROM studies WHERE pgn IS NOT NULL ORDER BY added_at, rowid',
    ))
      (
        id: row['id'] as String,
        folder: row['folder_id'] as String?,
        name: row['name'] as String,
        side: row['side'] as String,
        pgn: row['pgn'] as String,
        tags: row['tags'] as String,
        cards: row['cards'] as String?,
        goal: row['goal'] as String?,
        addedAt: DateTime.fromMillisecondsSinceEpoch(row['added_at'] as int),
        openedAt: switch (row['opened_at']) {
          final int time => DateTime.fromMillisecondsSinceEpoch(time),
          _ => null,
        },
      ),
  ];

  /// Adds it, or changes the one with the same identifier. That also brings back a deleted one.
  void save(StudyRow row, {required DateTime now}) => _database.execute(
    'INSERT INTO studies (id, folder_id, name, side, pgn, tags, cards, goal, added_at, opened_at, changed_at) '
    'VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?9, ?10, ?11) '
    'ON CONFLICT (id) DO UPDATE SET folder_id = ?2, name = ?3, side = ?4, pgn = ?5, tags = ?6, cards = ?7, '
    'goal = ?8, opened_at = ?10, changed_at = ?11',
    [
      row.id,
      row.folder,
      row.name,
      row.side,
      row.pgn,
      row.tags,
      row.cards,
      row.goal,
      row.addedAt.millisecondsSinceEpoch,
      row.openedAt?.millisecondsSinceEpoch,
      now.millisecondsSinceEpoch,
    ],
  );

  /// Only the moves go. The rest stays, so that an older backup does not bring it back.
  void delete(String id, {required DateTime now}) => _database.execute(
    'UPDATE studies SET pgn = NULL, changed_at = ? WHERE id = ?',
    [now.millisecondsSinceEpoch, id],
  );

  /// By their names.
  List<FolderRow> readFolders() => [
    for (final row in _database.select(
      'SELECT id, parent_id, name FROM folders WHERE name IS NOT NULL ORDER BY name COLLATE NOCASE, rowid',
    ))
      (id: row['id'] as String, parent: row['parent_id'] as String?, name: row['name'] as String),
  ];

  void saveFolder(FolderRow row, {required DateTime now}) => _database.execute(
    'INSERT INTO folders (id, parent_id, name, added_at, changed_at) VALUES (?1, ?2, ?3, ?4, ?4) '
    'ON CONFLICT (id) DO UPDATE SET parent_id = ?2, name = ?3, changed_at = ?4',
    [row.id, row.parent, row.name, now.millisecondsSinceEpoch],
  );

  /// Only the name goes, for the same reason as above.
  void deleteFolder(String id, {required DateTime now}) => _database.execute(
    'UPDATE folders SET name = NULL, changed_at = ? WHERE id = ?',
    [now.millisecondsSinceEpoch, id],
  );

  /// What happened to the cards of all studies, the oldest first.
  List<StudyLogRow> readLog() => [
    for (final row in _database.select(
      'SELECT study_id, card, event, done_at FROM study_log ORDER BY done_at',
    ))
      if (CardEvent.values.asNameMap()[row['event']] case final event?)
        (
          study: row['study_id'] as String,
          card: row['card'] as String,
          event: event,
          at: DateTime.fromMillisecondsSinceEpoch(row['done_at'] as int),
        ),
  ];

  /// When cards were trained.
  List<DateTime> readTimes() => [
    for (final row in _database.select(
      "SELECT done_at FROM study_log WHERE event <> 'restarted' ORDER BY done_at",
    ))
      DateTime.fromMillisecondsSinceEpoch(row['done_at'] as int),
  ];

  void addToLog(StudyLogRow row) => _database.execute(
    'INSERT OR REPLACE INTO study_log (study_id, card, event, done_at) VALUES (?, ?, ?, ?)',
    [row.study, row.card, row.event.name, row.at.millisecondsSinceEpoch],
  );
}
