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
];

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
Database prepareDatabase(Database database) {
  try {
    // Another window of the app may be writing.
    database.execute('PRAGMA busy_timeout = 3000');
    final version = database.userVersion;
    if (version > _steps.length) {
      throw StateError('The database is from a newer version of RookLab.');
    }
    for (final (index, step) in _steps.indexed.skip(version)) {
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
