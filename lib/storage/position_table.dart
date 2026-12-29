import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:sqlite3/sqlite3.dart';

/// Which positions occurred in which games. It follows from the games, so it is kept out of the backup, and is made
/// again when it is gone.
final positionStoreProvider = Provider<PositionStore>((ref) {
  final store = PositionStore.nextTo(ref.watch(databaseProvider));
  ref.onDispose(store.close);
  return store;
});

/// The file with the positions, which can be thrown away and begun again.
class PositionStore {
  PositionStore(this._path) {
    _open();
  }

  /// Belongs to the database with the [games]. If that is only in memory, so is this.
  factory PositionStore.nextTo(Database games) {
    final path = games.select('PRAGMA database_list').first['file'] as String?;
    if (path == null || path.isEmpty) return PositionStore(null);
    return PositionStore('${File(path).parent.path}${Platform.pathSeparator}positions.db');
  }

  String? _path;
  late Database _database;

  /// Null if it is only in memory.
  String? get path => _path;

  PositionTable get table => PositionTable(_database);

  /// Throws away what is there. Whoever notices that it is damaged does this.
  void remake() {
    _database.close();
    _delete();
    _open();
  }

  void close() => _database.close();

  void _open() {
    try {
      _database = PositionTable.open(_path);
      return;
    } on SqliteException catch (error, stackTrace) {
      reportStorageError(
        error,
        stackTrace,
        'while opening the index of positions, which is made again',
      );
    }
    _delete();
    try {
      _database = PositionTable.open(_path);
    } on SqliteException {
      // The app is worth more than its index, which then lasts until the app closes.
      _path = null;
      _database = PositionTable.open(null);
    }
  }

  void _delete() {
    final path = _path;
    if (path == null) return;
    for (final file in [File(path), File('$path-wal'), File('$path-shm')]) {
      try {
        if (file.existsSync()) file.deleteSync();
      } on FileSystemException {
        // Somebody else is using it. Opening it shows whether that matters.
      }
    }
  }
}

/// A game in the index.
typedef IndexedGame = ({
  int key,

  /// The game in the library. Null if it is only here.
  String? id,
  String? link,
  String? white,
  String? black,
  int? whiteRating,
  int? blackRating,

  /// As in PGN, with the time behind it if that is known, so that it can be sorted.
  String playedAt,

  /// As in PGN.
  String result,
  String? timeControl,
});

/// What is to be kept of a game. The [positions] are numbers, and so are the [moves] that were played in them. There is
/// no move in the last position.
typedef GameToIndex = ({
  IndexedGame game,

  /// Only for games that are not in the library.
  String? pgn,
  List<int> positions,
  List<int> moves,
});

/// One occurrence of a position: the game, after how many moves of either side, and what was played then.
typedef Occurrence = ({int game, int ply, int? move});

class PositionTable {
  PositionTable(this._database);

  final Database _database;

  /// Changes whenever the tables do, or what is in them. The index is made again then.
  static const _version = 1;

  static Database open(String? path) {
    final database = path == null ? sqlite3.openInMemory() : sqlite3.open(path);
    try {
      database
        ..execute('PRAGMA busy_timeout = 3000')
        // So that it can be read while it is being written.
        ..execute('PRAGMA journal_mode = WAL')
        ..execute('PRAGMA synchronous = NORMAL');
      if (database.userVersion != _version) {
        database.inTransaction(() {
          database
            ..execute(_schema)
            ..userVersion = _version;
        });
      }
      // Fails if it is damaged where it would be noticed first.
      database
        ..select('SELECT * FROM games LIMIT 1')
        ..select('SELECT * FROM positions LIMIT 1');
      return database;
    } on Object {
      database.close();
      rethrow;
    }
  }

  static const _schema = '''
  DROP TABLE IF EXISTS games;
  DROP TABLE IF EXISTS positions;
  DROP TABLE IF EXISTS pages;
  CREATE TABLE games (
    key INTEGER PRIMARY KEY AUTOINCREMENT,
    id TEXT UNIQUE,
    link TEXT,
    white TEXT COLLATE NOCASE,
    black TEXT COLLATE NOCASE,
    white_rating INTEGER,
    black_rating INTEGER,
    played_at TEXT NOT NULL,
    result TEXT NOT NULL,
    time_control TEXT,
    pgn TEXT
  ) STRICT;
  CREATE INDEX games_by_link ON games (link);
  CREATE TABLE positions (
    hash INTEGER NOT NULL,
    game INTEGER NOT NULL,
    ply INTEGER NOT NULL,
    move INTEGER,
    PRIMARY KEY (hash, game, ply)
  ) STRICT, WITHOUT ROWID;
  CREATE TABLE pages (
    site TEXT NOT NULL,
    name TEXT NOT NULL COLLATE NOCASE,
    next TEXT,
    PRIMARY KEY (site, name)
  ) STRICT;
  ''';

  /// The games of the library that are here.
  Set<String> readIds() => {
    for (final row in _database.select('SELECT id FROM games WHERE id IS NOT NULL'))
      row['id'] as String,
  };

  bool hasLink(String link) =>
      _database.select('SELECT 1 FROM games WHERE link = ? LIMIT 1', [link]).isNotEmpty;

  /// The games of the library, by their identifiers there.
  Map<String, IndexedGame> readKept() => {
    for (final row in _database.select('SELECT $_columns FROM games WHERE id IS NOT NULL'))
      row['id'] as String: _read(row),
  };

  /// The games of a player that are only here. Their links start with [linkStart].
  List<IndexedGame> readLoaded(String linkStart, String name) => [
    for (final row in _database.select(
      'SELECT $_columns FROM games WHERE id IS NULL AND (white = ?1 OR black = ?1) '
      'AND substr(link, 1, length(?2)) = ?2',
      [name, linkStart],
    ))
      _read(row),
  ];

  String? readPgn(int key) =>
      _database.select('SELECT pgn FROM games WHERE key = ?', [key]).firstOrNull?['pgn'] as String?;

  /// Where the position occurred, in the order of the games and the moves. The games can be gone.
  List<Occurrence> find(int position) => [
    for (final row in _database.select(
      'SELECT game, ply, move FROM positions WHERE hash = ? ORDER BY game, ply',
      [position],
    ))
      (game: row['game'] as int, ply: row['ply'] as int, move: row['move'] as int?),
  ];

  /// Adds [games], except those that are here already. One of the library takes the place of the same one that was only
  /// here.
  void add(Iterable<GameToIndex> games) => _database.inTransaction(() {
    final addGame = _database.prepare(
      'INSERT OR IGNORE INTO games (id, link, white, black, white_rating, black_rating, '
      'played_at, result, time_control, pgn) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
    );
    final addPosition = _database.prepare(
      'INSERT OR IGNORE INTO positions (hash, game, ply, move) VALUES (?, ?, ?, ?)',
    );
    try {
      for (final (:game, :pgn, :positions, :moves) in games) {
        final link = game.link;
        if (link != null) {
          if (game.id == null) {
            if (hasLink(link)) continue;
          } else {
            _database.execute('DELETE FROM games WHERE link = ? AND id IS NULL', [link]);
          }
        }
        addGame.execute([
          ...[game.id, link, game.white, game.black, game.whiteRating, game.blackRating],
          ...[game.playedAt, game.result, game.timeControl, pgn],
        ]);
        // Another window of the app may have been faster.
        if (_database.updatedRows == 0) continue;
        final key = _database.lastInsertRowId;
        for (var ply = 0; ply < positions.length; ply++) {
          addPosition.execute([
            positions[ply],
            key,
            ply,
            if (ply < moves.length) moves[ply] else null,
          ]);
        }
      }
    } finally {
      addGame.close();
      addPosition.close();
    }
  });

  void removeIds(Iterable<String> ids) => _database.inTransaction(() {
    for (final id in ids) {
      _database.execute('DELETE FROM games WHERE id = ?', [id]);
    }
  });

  /// Removes the positions of games that are gone. This looks at every position, so it is not done for each game.
  void sweep() =>
      _database.execute('DELETE FROM positions WHERE game NOT IN (SELECT key FROM games)');

  /// Where to go on loading the games of a player. Null if nothing was loaded yet, and `next` is null at the end.
  ({String? next})? readPage(String site, String name) => switch (_database.select(
    'SELECT next FROM pages WHERE site = ? AND name = ?',
    [site, name],
  )) {
    [final row] => (next: row['next'] as String?),
    _ => null,
  };

  void setPage(String site, String name, String? next) => _database.execute(
    'INSERT OR REPLACE INTO pages (site, name, next) VALUES (?, ?, ?)',
    [site, name, next],
  );

  static const _columns =
      'key, id, link, white, black, white_rating, black_rating, played_at, result, time_control';

  static IndexedGame _read(Row row) => (
    key: row['key'] as int,
    id: row['id'] as String?,
    link: row['link'] as String?,
    white: row['white'] as String?,
    black: row['black'] as String?,
    whiteRating: row['white_rating'] as int?,
    blackRating: row['black_rating'] as int?,
    playedAt: row['played_at'] as String,
    result: row['result'] as String,
    timeControl: row['time_control'] as String?,
  );
}
