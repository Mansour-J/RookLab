import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:sqlite3/sqlite3.dart';

/// Where games are kept.
///
/// Overridden in `loadApp`, which opens it.
final databaseProvider = Provider<Database>(
  (ref) => throw StateError('databaseProvider has no value until loadApp() overrides it.'),
);

/// Whether the games could not be opened, so that the database is an empty one in memory.
final isDatabaseTemporaryProvider = Provider<bool>((ref) => false);

/// Opens a database that is gone when the app closes.
Database openTemporaryDatabase() => prepareDatabase(sqlite3.openInMemory());

/// What has to happen to a database to get from each version to the next. Never change what has been
/// released: add a step instead.
const _steps = [
  '''
  CREATE TABLE games (
    id TEXT NOT NULL PRIMARY KEY,
    pgn TEXT NOT NULL,
    white TEXT,
    black TEXT,
    event TEXT,
    date TEXT,
    result TEXT NOT NULL,
    moves INTEGER NOT NULL,
    side TEXT,
    analysis TEXT,
    white_accuracy REAL,
    black_accuracy REAL,
    added_at INTEGER NOT NULL,
    changed_at INTEGER NOT NULL
  ) STRICT;
  CREATE INDEX games_by_player ON games (white, black);
  ''',
  '''
  CREATE TABLE reviews (
    id TEXT NOT NULL PRIMARY KEY,
    kind TEXT NOT NULL,
    item TEXT NOT NULL,
    game_id TEXT,
    level INTEGER NOT NULL,
    due_at INTEGER,
    added_at INTEGER NOT NULL,
    changed_at INTEGER NOT NULL
  ) STRICT;
  CREATE UNIQUE INDEX reviews_by_item ON reviews (kind, ifnull(game_id, ''), item);
  CREATE TABLE attempts (
    id TEXT NOT NULL PRIMARY KEY,
    kind TEXT NOT NULL,
    item TEXT NOT NULL,
    is_solved INTEGER NOT NULL,
    rating INTEGER,
    done_at INTEGER NOT NULL
  ) STRICT;
  CREATE INDEX attempts_by_time ON attempts (done_at);
  ALTER TABLE games ADD COLUMN mistakes_taken INTEGER NOT NULL DEFAULT 0;
  ''',
  // Where a game was played, and how fast, was only in its text until now.
  '''
  CREATE TABLE players (
    site TEXT NOT NULL,
    name TEXT NOT NULL COLLATE NOCASE,
    is_user INTEGER NOT NULL,
    seen_at INTEGER NOT NULL,
    PRIMARY KEY (site, name)
  ) STRICT;
  ALTER TABLE games ADD COLUMN link TEXT;
  ALTER TABLE games ADD COLUMN time_control TEXT;
  UPDATE games SET time_control = substr(pgn, instr(pgn, '[TimeControl "') + 14)
    WHERE instr(pgn, '[TimeControl "') > 0;
  UPDATE games SET time_control = substr(time_control, 1, instr(time_control, '"') - 1)
    WHERE time_control IS NOT NULL;
  UPDATE games SET link = substr(pgn, instr(pgn, '[Site "https://lichess.org/') + 7, 28)
    WHERE pgn GLOB '*[[]Site "https://lichess.org/[0-9A-Za-z][0-9A-Za-z][0-9A-Za-z][0-9A-Za-z][0-9A-Za-z][0-9A-Za-z][0-9A-Za-z][0-9A-Za-z]"*';
  UPDATE games SET link = 'https://lichess.org/' ||
    substr(pgn, instr(pgn, '[Site "https://lichess.org/game/') + 32, 8)
    WHERE pgn GLOB '*[[]Site "https://lichess.org/game/[0-9A-Za-z][0-9A-Za-z][0-9A-Za-z][0-9A-Za-z][0-9A-Za-z][0-9A-Za-z][0-9A-Za-z][0-9A-Za-z]"*';
  UPDATE games SET link = substr(pgn, instr(pgn, '[Link "https://www.chess.com/game/') + 7)
    WHERE instr(pgn, '[Link "https://www.chess.com/game/') > 0;
  UPDATE games SET link = substr(link, 1, instr(link, '"') - 1) WHERE instr(link, '"') > 0;
  CREATE INDEX games_by_link ON games (link);
  ''',
  // What a game says about how the user plays. It follows from the rest, and is only kept to save time.
  'ALTER TABLE games ADD COLUMN facts TEXT;',
  // As the site sent it, so that it is there without the internet.
  'ALTER TABLE players ADD COLUMN picture BLOB;',
  '''
  CREATE TABLE runs (
    id TEXT NOT NULL PRIMARY KEY,
    kind TEXT NOT NULL,
    score INTEGER NOT NULL,
    highest INTEGER NOT NULL,
    moves INTEGER NOT NULL,
    errors INTEGER NOT NULL,
    best_combo INTEGER,
    time INTEGER,
    started_at INTEGER NOT NULL,
    changed_at INTEGER NOT NULL,
    open TEXT
  ) STRICT;
  CREATE INDEX runs_by_score ON runs (kind, score);
  ''',
  // Puzzles from the user's own games. The same puzzle can come up in more than one of them.
  '''
  CREATE TABLE own_puzzles (
    id TEXT NOT NULL PRIMARY KEY,
    site TEXT NOT NULL,
    player TEXT NOT NULL,
    fen TEXT NOT NULL,
    line TEXT NOT NULL,
    alternatives TEXT NOT NULL,
    themes TEXT NOT NULL,
    difficulty INTEGER NOT NULL,
    quality REAL NOT NULL,
    is_only_move INTEGER NOT NULL,
    status TEXT NOT NULL,
    added_at INTEGER NOT NULL,
    decided_at INTEGER
  ) STRICT;
  CREATE TABLE own_puzzle_games (
    puzzle_id TEXT NOT NULL,
    game_id TEXT NOT NULL,
    side TEXT NOT NULL,
    ply INTEGER NOT NULL,
    played TEXT NOT NULL,
    PRIMARY KEY (puzzle_id, game_id, ply)
  ) STRICT;
  CREATE INDEX own_puzzles_by_game ON own_puzzle_games (game_id, side);
  CREATE TABLE own_puzzle_searches (
    game_id TEXT NOT NULL,
    side TEXT NOT NULL,
    PRIMARY KEY (game_id, side)
  ) STRICT, WITHOUT ROWID;
  ALTER TABLE attempts ADD COLUMN themes TEXT;
  ''',
  // Files with many games, to read. They are no games of anybody, so they are not among the others. The
  // text comes last, so that the contents of a book can be read without it.
  '''
  CREATE TABLE books (
    id TEXT NOT NULL PRIMARY KEY,
    title TEXT NOT NULL,
    length INTEGER NOT NULL,
    place INTEGER,
    added_at INTEGER NOT NULL,
    opened_at INTEGER,
    changed_at INTEGER NOT NULL
  ) STRICT;
  CREATE TABLE book_games (
    book_id TEXT NOT NULL,
    number INTEGER NOT NULL,
    white TEXT,
    black TEXT,
    event TEXT,
    date TEXT,
    result TEXT,
    path TEXT,
    read_at INTEGER,
    is_marked INTEGER NOT NULL DEFAULT 0,
    pgn TEXT NOT NULL,
    PRIMARY KEY (book_id, number)
  ) STRICT;
  ''',
  // The games against bots that count for the records. To begin with, those from the library that have a
  // result, unless somebody had set up the position: only ordinary chess has no FEN, and in Chess960 both sides
  // have the same eight pieces behind their pawns.
  '''
  CREATE TABLE bot_games (
    id TEXT NOT NULL PRIMARY KEY,
    bot TEXT NOT NULL,
    outcome TEXT NOT NULL,
    played_at INTEGER NOT NULL
  ) STRICT;
  INSERT INTO bot_games (id, bot, outcome, played_at)
    SELECT id, bot,
      CASE result WHEN '1/2-1/2' THEN 'drawn' WHEN win THEN 'won' ELSE 'lost' END, added_at
    FROM (
      SELECT id, pgn, result, added_at, instr(pgn, '[FEN "') + 6 AS fen,
        iif(side = 'white', black, white) AS bot, iif(side = 'white', '1-0', '0-1') AS win
      FROM games WHERE event = 'RookLab' AND side IN ('white', 'black')
    )
    WHERE result IN ('1-0', '0-1', '1/2-1/2') AND bot GLOB '* [1-9]*' AND (fen = 6 OR (
      substr(pgn, fen, 8) NOT GLOB '*[0-9]*'
      AND substr(pgn, fen + 8, 27) = '/pppppppp/8/8/8/8/PPPPPPPP/'
      AND substr(pgn, fen + 35, 8) = upper(substr(pgn, fen, 8))
      AND substr(pgn, fen + 43, 14) = ' w KQkq - 0 1"'));
  ''',
  // The accounts of a player that belong to the same person. Those that were separated again stay here without a
  // person, so that a backup from before does not join them once more.
  '''
  CREATE TABLE people (
    site TEXT NOT NULL,
    name TEXT NOT NULL COLLATE NOCASE,
    person TEXT,
    changed_at INTEGER NOT NULL,
    PRIMARY KEY (site, name)
  ) STRICT;
  ''',
  // What the user wants to play. A deleted one stays here without its moves, for the same reason.
  '''
  CREATE TABLE repertoires (
    id TEXT NOT NULL PRIMARY KEY,
    name TEXT NOT NULL,
    side TEXT NOT NULL,
    pgn TEXT,
    added_at INTEGER NOT NULL,
    changed_at INTEGER NOT NULL
  ) STRICT;
  ''',
  // Sets of puzzles that are solved again and again. Each keeps its puzzles, because the file that they are from can
  // be deleted. A deleted set stays here without them, for the same reason as above.
  '''
  CREATE TABLE woodpecker_sets (
    id TEXT NOT NULL PRIMARY KEY,
    name TEXT NOT NULL,
    theme TEXT,
    cycles INTEGER NOT NULL,
    goal INTEGER,
    break_days INTEGER NOT NULL,
    cycle_order TEXT NOT NULL,
    is_deleted INTEGER NOT NULL DEFAULT 0,
    added_at INTEGER NOT NULL,
    changed_at INTEGER NOT NULL
  ) STRICT;
  CREATE TABLE woodpecker_puzzles (
    set_id TEXT NOT NULL,
    place INTEGER NOT NULL,
    puzzle TEXT NOT NULL,
    rating INTEGER NOT NULL,
    fen TEXT NOT NULL,
    moves TEXT NOT NULL,
    themes TEXT NOT NULL,
    PRIMARY KEY (set_id, place)
  ) STRICT;
  CREATE TABLE woodpecker_cycles (
    set_id TEXT NOT NULL,
    number INTEGER NOT NULL,
    started_at INTEGER NOT NULL,
    ended_at INTEGER,
    PRIMARY KEY (set_id, number)
  ) STRICT, WITHOUT ROWID;
  CREATE TABLE woodpecker_attempts (
    set_id TEXT NOT NULL,
    number INTEGER NOT NULL,
    puzzle TEXT NOT NULL,
    is_solved INTEGER NOT NULL,
    time INTEGER NOT NULL,
    done_at INTEGER NOT NULL,
    PRIMARY KEY (set_id, number, puzzle)
  ) STRICT, WITHOUT ROWID;
  ''',
  // Sets of which each puzzle comes back when it is due. The log says what happened to each of them, and everything else
  // follows from that. As above, a deleted set stays here without its puzzles.
  '''
  CREATE TABLE spaced_sets (
    id TEXT NOT NULL PRIMARY KEY,
    name TEXT NOT NULL,
    themes TEXT,
    plan TEXT NOT NULL,
    is_deleted INTEGER NOT NULL DEFAULT 0,
    added_at INTEGER NOT NULL,
    changed_at INTEGER NOT NULL
  ) STRICT;
  CREATE TABLE spaced_puzzles (
    set_id TEXT NOT NULL,
    place INTEGER NOT NULL,
    puzzle TEXT NOT NULL,
    rating INTEGER NOT NULL,
    fen TEXT NOT NULL,
    moves TEXT NOT NULL,
    themes TEXT NOT NULL,
    PRIMARY KEY (set_id, place)
  ) STRICT;
  CREATE TABLE spaced_log (
    set_id TEXT NOT NULL,
    puzzle TEXT NOT NULL,
    event TEXT NOT NULL,
    time INTEGER NOT NULL,
    done_at INTEGER NOT NULL,
    UNIQUE (set_id, puzzle, done_at, event)
  ) STRICT;
  ''',
  // What the user keeps to study, in folders, and books with diagrams. As above, deleted ones stay here without what was
  // in them. The log says what happened to each card of a study, and when it is due follows from that.
  '''
  CREATE TABLE folders (
    id TEXT NOT NULL PRIMARY KEY,
    parent_id TEXT,
    name TEXT,
    added_at INTEGER NOT NULL,
    changed_at INTEGER NOT NULL
  ) STRICT;
  CREATE TABLE studies (
    id TEXT NOT NULL PRIMARY KEY,
    folder_id TEXT,
    name TEXT NOT NULL,
    side TEXT NOT NULL,
    pgn TEXT,
    tags TEXT NOT NULL DEFAULT '',
    cards TEXT,
    goal TEXT,
    added_at INTEGER NOT NULL,
    opened_at INTEGER,
    changed_at INTEGER NOT NULL
  ) STRICT;
  CREATE TABLE study_log (
    study_id TEXT NOT NULL,
    card TEXT NOT NULL,
    event TEXT NOT NULL,
    done_at INTEGER NOT NULL,
    PRIMARY KEY (study_id, card, done_at)
  ) STRICT, WITHOUT ROWID;
  ALTER TABLE books ADD COLUMN is_pinned INTEGER NOT NULL DEFAULT 0;
  CREATE TABLE documents (
    id TEXT NOT NULL PRIMARY KEY,
    title TEXT NOT NULL,
    format TEXT NOT NULL,
    pages INTEGER NOT NULL,
    place INTEGER,
    is_pinned INTEGER NOT NULL DEFAULT 0,
    is_deleted INTEGER NOT NULL DEFAULT 0,
    added_at INTEGER NOT NULL,
    opened_at INTEGER,
    changed_at INTEGER NOT NULL
  ) STRICT;
  CREATE TABLE document_pages (
    document_id TEXT NOT NULL,
    page INTEGER NOT NULL,
    eyes INTEGER NOT NULL,
    PRIMARY KEY (document_id, page)
  ) STRICT, WITHOUT ROWID;
  CREATE TABLE diagrams (
    document_id TEXT NOT NULL,
    page INTEGER NOT NULL,
    number INTEGER NOT NULL,
    corners TEXT NOT NULL,
    fen TEXT NOT NULL,
    certainty REAL NOT NULL,
    is_corrected INTEGER NOT NULL DEFAULT 0,
    note TEXT,
    changed_at INTEGER NOT NULL,
    PRIMARY KEY (document_id, page, number)
  ) STRICT;
  ''',
];

/// The version that this app makes.
int get databaseVersion => _steps.length;

/// Opens the file with the database. If it is damaged it is set aside, because an app without games is
/// better than an app that does not start.
Future<Database> openDatabase() async {
  final directory = await getApplicationSupportDirectory();
  final path = '${directory.path}${Platform.pathSeparator}rooklab.db';
  return openDatabaseFile(path);
}

/// Opens the database at [path], and makes it if it is not there yet.
Database openDatabaseFile(String path) {
  try {
    return prepareDatabase(sqlite3.open(path));
  } on SqliteException catch (error, stackTrace) {
    // Anything else, such as a full disk, says nothing about the file.
    if (!const {SqlError.SQLITE_CORRUPT, SqlError.SQLITE_NOTADB}.contains(error.resultCode)) {
      rethrow;
    }
    reportStorageError(error, stackTrace, 'while opening the database, which now starts empty');
    File(path).renameSync('$path.unreadable');
    // What was still to be written belongs to the old file.
    final journal = File('$path-journal');
    if (journal.existsSync()) journal.deleteSync();
    return prepareDatabase(sqlite3.open(path));
  }
}

/// Brings [database] up to date. Closes it if that fails.
///
/// Tests stop at an earlier version with [upTo].
Database prepareDatabase(Database database, {int? upTo}) {
  try {
    // Another window of the app may be writing.
    database.execute('PRAGMA busy_timeout = 3000');
    final version = database.userVersion;
    if (version > _steps.length) {
      throw StateError('The database is from a newer version of RookLab.');
    }
    for (final (index, step) in _steps.take(upTo ?? _steps.length).indexed.skip(version)) {
      database.inTransaction(() {
        database
          ..execute(step)
          ..userVersion = index + 1;
      });
    }
    return database;
  } on Object {
    database.close();
    rethrow;
  }
}

extension Transactions on Database {
  /// Does all of [action], or nothing if it throws.
  T inTransaction<T>(T Function() action) {
    execute('BEGIN IMMEDIATE');
    try {
      final result = action();
      execute('COMMIT');
      return result;
    } on Object {
      if (!autocommit) execute('ROLLBACK');
      rethrow;
    }
  }
}
