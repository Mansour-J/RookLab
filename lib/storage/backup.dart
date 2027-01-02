import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:sqlite3/sqlite3.dart';

/// How often the user has taken over a backup. Everything that shows what is stored watches this, and
/// reads it again.
final restoredProvider = NotifierProvider<_Restored, int>(_Restored.new);

class _Restored extends Notifier<int> {
  @override
  int build() => 0;

  void add() => state++;
}

/// A file is not a backup, or only a part of one.
class NotABackup implements Exception {
  const NotABackup();
}

/// A backup is from a newer version of the app, which keeps things that this one does not know.
class NewerBackup implements Exception {
  const NewerBackup();
}

final backupProvider = Provider<Backup>(Backup.new);

/// Puts everything that the user has into one file, and takes it from there.
///
/// The file is a compressed copy of the database, with the settings in a table of its own. It leaves out
/// what is on the board at the moment, and settings that are only about this device.
class Backup {
  Backup(this._ref);

  final Ref _ref;

  static final _keys = PreferenceKey.values.where((key) => !key.isOnlyHere);

  Uint8List make() => _inFolder((path) {
    _ref.read(databaseProvider).execute('VACUUM INTO ?', [path]);
    final copy = sqlite3.open(path);
    try {
      final preferences = _ref.read(preferencesProvider);
      copy.execute(
        'CREATE TABLE settings (name TEXT NOT NULL PRIMARY KEY, value TEXT NOT NULL) STRICT',
      );
      for (final key in _keys) {
        if (preferences.get(key.storageKey) case final String value) {
          copy.execute('INSERT INTO settings VALUES (?, ?)', [key.storageKey, value]);
        }
      }
    } finally {
      copy.close();
    }
    return Uint8List.fromList(gzip.encode(File(path).readAsBytesSync()));
  });

  /// Adds what is in the backup to what is here, and returns the number of games that are new. Where both
  /// have the same thing, the one that was changed last is kept. The settings become those of the backup, but
  /// not those about this device.
  ///
  /// Throws [NotABackup] or [NewerBackup], and then changes nothing.
  Future<int> restore(Uint8List bytes) async {
    final settings = <String, String>{};
    final added = _inFolder((path) {
      try {
        File(path).writeAsBytesSync(gzip.decode(bytes));
      } on FormatException {
        throw const NotABackup();
      }
      _check(path, settings);
      return _merge(path);
    });
    final preferences = _ref.read(preferencesProvider);
    // What was chosen in an older version counts for as long as nothing newer hides it.
    const newer = [PreferenceKey.reportKind, PreferenceKey.quickLimit, PreferenceKey.deepLimit];
    if (settings.containsKey(PreferenceKey.gameDepth.storageKey) &&
        !newer.any((key) => settings.containsKey(key.storageKey))) {
      for (final key in newer) {
        await preferences.remove(key.storageKey);
      }
    }
    for (final MapEntry(:key, :value) in settings.entries) {
      await preferences.setString(key, value);
    }
    _ref.read(restoredProvider.notifier).add();
    return added;
  }

  /// Makes sure that the file at [path] can be used, brings it up to date, and reads its [settings].
  void _check(String path, Map<String, String> settings) {
    Database? file;
    try {
      file = sqlite3.open(path);
      // Functions in it could do more than hold data.
      file.execute('PRAGMA trusted_schema = OFF');
      final isWhole = file.select('PRAGMA quick_check').singleOrNull?.values.single == 'ok';
      final names = {
        for (final row in file.select("SELECT name FROM sqlite_schema WHERE type = 'table'"))
          row['name'],
      };
      final others = file.select("SELECT 1 FROM sqlite_schema WHERE type IN ('view', 'trigger')");
      if (!isWhole || !names.containsAll({'games', 'settings'}) || others.isNotEmpty) {
        throw const NotABackup();
      }
      if (file.userVersion > databaseVersion) throw const NewerBackup();
      final known = {for (final key in _keys) key.storageKey};
      for (final row in file.select('SELECT name, value FROM settings')) {
        if (known.contains(row['name'])) settings[row['name'] as String] = row['value'] as String;
      }
      prepareDatabase(file);
    } on SqliteException {
      throw const NotABackup();
    } finally {
      file?.close();
    }
  }

  int _merge(String path) {
    final database = _ref.read(databaseProvider)
      // Android has no folder for the temporary files of SQLite.
      ..execute('PRAGMA temp_store = MEMORY')
      ..execute('ATTACH DATABASE ? AS backup', [path]);
    try {
      return database.inTransaction(() {
        final before = _count(database);
        _merges.forEach(database.execute);
        return _count(database) - before;
      });
    } on SqliteException {
      // It has the right tables, but something else in them.
      throw const NotABackup();
    } finally {
      database.execute('DETACH DATABASE backup');
    }
  }

  static int _count(Database database) =>
      database.select('SELECT count(*) AS count FROM main.games').single['count'] as int;

  static T _inFolder<T>(T Function(String path) action) {
    final folder = Directory.systemTemp.createTempSync('rooklab');
    try {
      return action('${folder.path}${Platform.pathSeparator}backup.db');
    } finally {
      folder.deleteSync(recursive: true);
    }
  }
}

const _merges = [
  // The same game has another identifier if it was added on both devices.
  '''
  CREATE TEMP TABLE same_games AS
    SELECT theirs.id AS theirs, min(ours.id) AS ours
    FROM backup.games AS theirs JOIN main.games AS ours
      ON ours.link = theirs.link
      OR (ours.white IS theirs.white AND ours.black IS theirs.black AND ours.pgn = theirs.pgn)
    WHERE theirs.id NOT IN (SELECT id FROM main.games)
    GROUP BY theirs.id
  ''',
  '''
  UPDATE OR IGNORE backup.games SET id = (SELECT ours FROM same_games WHERE theirs = id)
    WHERE id IN (SELECT theirs FROM same_games)
  ''',
  '''
  UPDATE OR IGNORE backup.reviews
    SET game_id = (SELECT ours FROM same_games WHERE theirs = game_id)
    WHERE game_id IN (SELECT theirs FROM same_games)
  ''',
  '''
  UPDATE OR IGNORE backup.own_puzzle_games
    SET game_id = (SELECT ours FROM same_games WHERE theirs = game_id)
    WHERE game_id IN (SELECT theirs FROM same_games)
  ''',
  '''
  UPDATE OR IGNORE backup.own_puzzle_searches
    SET game_id = (SELECT ours FROM same_games WHERE theirs = game_id)
    WHERE game_id IN (SELECT theirs FROM same_games)
  ''',
  '''
  UPDATE OR IGNORE backup.bot_games SET id = (SELECT ours FROM same_games WHERE theirs = id)
    WHERE id IN (SELECT theirs FROM same_games)
  ''',
  'DROP TABLE same_games',
  // Which games have been searched goes with their analysis, and that of the later one is kept.
  '''
  DELETE FROM main.own_puzzle_searches WHERE EXISTS (
    SELECT 1 FROM main.games AS ours JOIN backup.games AS theirs USING (id)
    WHERE id = game_id AND theirs.changed_at > ours.changed_at)
  ''',
  '''
  INSERT OR IGNORE INTO main.own_puzzle_searches (game_id, side)
    SELECT game_id, side FROM backup.own_puzzle_searches WHERE NOT EXISTS (
      SELECT 1 FROM main.games AS ours JOIN backup.games AS theirs USING (id)
      WHERE id = game_id AND ours.changed_at > theirs.changed_at)
  ''',
  '''
  INSERT INTO main.games (id, pgn, white, black, event, date, result, moves, side, analysis,
      white_accuracy, black_accuracy, added_at, changed_at, mistakes_taken, link, time_control, facts)
    SELECT id, pgn, white, black, event, date, result, moves, side, analysis,
      white_accuracy, black_accuracy, added_at, changed_at, mistakes_taken, link, time_control, facts
    FROM backup.games WHERE true ORDER BY rowid
    ON CONFLICT (id) DO UPDATE SET pgn = excluded.pgn, white = excluded.white,
      black = excluded.black, event = excluded.event, date = excluded.date, result = excluded.result,
      moves = excluded.moves, side = excluded.side, analysis = excluded.analysis,
      white_accuracy = excluded.white_accuracy, black_accuracy = excluded.black_accuracy,
      changed_at = excluded.changed_at, mistakes_taken = excluded.mistakes_taken,
      link = excluded.link, time_control = excluded.time_control, facts = excluded.facts
      WHERE excluded.changed_at > changed_at
  ''',
  '''
  DELETE FROM main.reviews WHERE EXISTS (
    SELECT 1 FROM backup.reviews AS theirs
    WHERE theirs.kind = reviews.kind AND theirs.item = reviews.item
      AND theirs.game_id IS reviews.game_id AND theirs.changed_at > reviews.changed_at)
  ''',
  '''
  INSERT OR IGNORE INTO main.reviews (id, kind, item, game_id, level, due_at, added_at, changed_at)
    SELECT id, kind, item, game_id, level, due_at, added_at, changed_at
    FROM backup.reviews ORDER BY rowid
  ''',
  '''
  INSERT OR IGNORE INTO main.attempts (id, kind, item, is_solved, rating, done_at, themes)
    SELECT id, kind, item, is_solved, rating, done_at, themes FROM backup.attempts ORDER BY rowid
  ''',
  // A run can only be continued where it was begun. Elsewhere it is over.
  '''
  INSERT INTO main.runs (id, kind, score, highest, moves, errors, best_combo, time, started_at,
      changed_at, open)
    SELECT id, kind, score, highest, moves, errors, best_combo, time, started_at, changed_at, NULL
    FROM backup.runs WHERE true ORDER BY rowid
    ON CONFLICT (id) DO UPDATE SET score = excluded.score, highest = excluded.highest,
      moves = excluded.moves, errors = excluded.errors, best_combo = excluded.best_combo,
      time = excluded.time, changed_at = excluded.changed_at, open = NULL
      WHERE excluded.changed_at > changed_at
  ''',
  '''
  INSERT OR IGNORE INTO main.bot_games (id, bot, outcome, played_at)
    SELECT id, bot, outcome, played_at FROM backup.bot_games ORDER BY rowid
  ''',
  // The name of a puzzle says what it is, so both devices call it the same.
  '''
  INSERT INTO main.own_puzzles (id, site, player, fen, line, alternatives, themes, difficulty, quality,
      is_only_move, status, added_at, decided_at)
    SELECT id, site, player, fen, line, alternatives, themes, difficulty, quality, is_only_move, status,
      added_at, decided_at
    FROM backup.own_puzzles WHERE true
    ON CONFLICT (id) DO UPDATE SET status = excluded.status, decided_at = excluded.decided_at
      WHERE excluded.decided_at > ifnull(decided_at, 0)
  ''',
  '''
  INSERT OR IGNORE INTO main.own_puzzle_games (puzzle_id, game_id, side, ply, played)
    SELECT puzzle_id, game_id, side, ply, played FROM backup.own_puzzle_games ORDER BY rowid
  ''',
  '''
  INSERT INTO main.players (site, name, is_user, seen_at, picture)
    SELECT site, name, is_user, seen_at, picture FROM backup.players WHERE true
    ON CONFLICT (site, name) DO UPDATE SET is_user = max(is_user, excluded.is_user),
      seen_at = max(seen_at, excluded.seen_at), picture = ifnull(picture, excluded.picture)
  ''',
  '''
  INSERT INTO main.people (site, name, person, changed_at)
    SELECT site, name, person, changed_at FROM backup.people WHERE true
    ON CONFLICT (site, name) DO UPDATE SET person = excluded.person, changed_at = excluded.changed_at
      WHERE excluded.changed_at > changed_at
  ''',
  // Two versions of the moves cannot be joined without asking, so the later one is kept.
  '''
  INSERT INTO main.repertoires (id, name, side, pgn, added_at, changed_at)
    SELECT id, name, side, pgn, added_at, changed_at FROM backup.repertoires WHERE true ORDER BY rowid
    ON CONFLICT (id) DO UPDATE SET name = excluded.name, side = excluded.side, pgn = excluded.pgn,
      changed_at = excluded.changed_at
      WHERE excluded.changed_at > changed_at
  ''',
  // The puzzles of a set never change. So only a set that is there, and not deleted later, needs them.
  '''
  INSERT INTO main.woodpecker_sets (id, name, theme, cycles, goal, break_days, cycle_order, is_deleted,
      added_at, changed_at)
    SELECT id, name, theme, cycles, goal, break_days, cycle_order, is_deleted, added_at, changed_at
    FROM backup.woodpecker_sets WHERE true ORDER BY rowid
    ON CONFLICT (id) DO UPDATE SET name = excluded.name, cycles = excluded.cycles, goal = excluded.goal,
      break_days = excluded.break_days, cycle_order = excluded.cycle_order,
      is_deleted = excluded.is_deleted, changed_at = excluded.changed_at
      WHERE excluded.changed_at > changed_at
  ''',
  '''
  INSERT OR IGNORE INTO main.woodpecker_puzzles (set_id, place, puzzle, rating, fen, moves, themes)
    SELECT set_id, place, puzzle, rating, fen, moves, themes FROM backup.woodpecker_puzzles
  ''',
  '''
  DELETE FROM main.woodpecker_puzzles
    WHERE set_id IN (SELECT id FROM main.woodpecker_sets WHERE is_deleted)
  ''',
  // The same cycle on two devices is one cycle, and what was done first in it counts.
  '''
  INSERT INTO main.woodpecker_cycles (set_id, number, started_at, ended_at)
    SELECT set_id, number, started_at, ended_at FROM backup.woodpecker_cycles WHERE true
    ON CONFLICT (set_id, number) DO UPDATE SET started_at = min(started_at, excluded.started_at),
      ended_at = ifnull(ended_at, excluded.ended_at)
  ''',
  '''
  INSERT INTO main.woodpecker_attempts (set_id, number, puzzle, is_solved, time, done_at)
    SELECT set_id, number, puzzle, is_solved, time, done_at FROM backup.woodpecker_attempts WHERE true
    ON CONFLICT (set_id, number, puzzle) DO UPDATE SET is_solved = excluded.is_solved,
      time = excluded.time, done_at = excluded.done_at
      WHERE excluded.done_at < done_at
  ''',
  // The same with the sets of which each puzzle comes back on its own.
  '''
  INSERT INTO main.spaced_sets (id, name, themes, plan, is_deleted, added_at, changed_at)
    SELECT id, name, themes, plan, is_deleted, added_at, changed_at
    FROM backup.spaced_sets WHERE true ORDER BY rowid
    ON CONFLICT (id) DO UPDATE SET name = excluded.name, plan = excluded.plan,
      is_deleted = excluded.is_deleted, changed_at = excluded.changed_at
      WHERE excluded.changed_at > changed_at
  ''',
  '''
  INSERT OR IGNORE INTO main.spaced_puzzles (set_id, place, puzzle, rating, fen, moves, themes)
    SELECT set_id, place, puzzle, rating, fen, moves, themes FROM backup.spaced_puzzles
  ''',
  '''
  DELETE FROM main.spaced_puzzles WHERE set_id IN (SELECT id FROM main.spaced_sets WHERE is_deleted)
  ''',
  // Everything that happened on either device has happened.
  '''
  INSERT OR IGNORE INTO main.spaced_log (set_id, puzzle, event, time, done_at)
    SELECT set_id, puzzle, event, time, done_at FROM backup.spaced_log ORDER BY rowid
  ''',
  // The games of a book do not change, only how far the user is.
  '''
  INSERT OR IGNORE INTO main.book_games (book_id, number, white, black, event, date, result, path,
      read_at, is_marked, pgn)
    SELECT book_id, number, white, black, event, date, result, path, read_at, is_marked, pgn
    FROM backup.book_games WHERE book_id IN (SELECT id FROM backup.books)
  ''',
  '''
  UPDATE main.book_games SET path = theirs.path, read_at = theirs.read_at,
      is_marked = max(book_games.is_marked, theirs.is_marked)
    FROM backup.book_games AS theirs
    WHERE theirs.book_id = book_games.book_id AND theirs.number = book_games.number
      AND ifnull(theirs.read_at, 0) > ifnull(book_games.read_at, 0)
  ''',
  '''
  INSERT INTO main.books
      (id, title, length, place, added_at, opened_at, changed_at, is_pinned)
    SELECT id, title, length, place, added_at, opened_at, changed_at, is_pinned FROM backup.books
    WHERE true ORDER BY rowid
    ON CONFLICT (id) DO UPDATE SET title = excluded.title, place = excluded.place,
      is_pinned = excluded.is_pinned, opened_at = excluded.opened_at, changed_at = excluded.changed_at
      WHERE excluded.changed_at > changed_at
  ''',
  '''
  INSERT INTO main.folders (id, parent_id, name, added_at, changed_at)
    SELECT id, parent_id, name, added_at, changed_at FROM backup.folders WHERE true ORDER BY rowid
    ON CONFLICT (id) DO UPDATE SET parent_id = excluded.parent_id, name = excluded.name,
      changed_at = excluded.changed_at
      WHERE excluded.changed_at > changed_at
  ''',
  // Like repertoires: two versions of the moves cannot be joined without asking.
  '''
  INSERT INTO main.studies (id, folder_id, name, side, pgn, tags, cards, goal, added_at, opened_at, changed_at)
    SELECT id, folder_id, name, side, pgn, tags, cards, goal, added_at, opened_at, changed_at
    FROM backup.studies WHERE true ORDER BY rowid
    ON CONFLICT (id) DO UPDATE SET folder_id = excluded.folder_id, name = excluded.name, side = excluded.side,
      pgn = excluded.pgn, tags = excluded.tags, cards = excluded.cards, goal = excluded.goal,
      opened_at = excluded.opened_at, changed_at = excluded.changed_at
      WHERE excluded.changed_at > changed_at
  ''',
  '''
  INSERT OR IGNORE INTO main.study_log (study_id, card, event, done_at)
    SELECT study_id, card, event, done_at FROM backup.study_log
  ''',
  // The files of the books are not in a backup. What was found in them, and the notes, are there when the same file is
  // opened again.
  '''
  INSERT INTO main.documents (id, title, format, pages, place, is_pinned, is_deleted, added_at, opened_at, changed_at)
    SELECT id, title, format, pages, place, is_pinned, is_deleted, added_at, opened_at, changed_at
    FROM backup.documents WHERE true ORDER BY rowid
    ON CONFLICT (id) DO UPDATE SET title = excluded.title, place = excluded.place, is_pinned = excluded.is_pinned,
      is_deleted = excluded.is_deleted, opened_at = excluded.opened_at, changed_at = excluded.changed_at
      WHERE excluded.changed_at > changed_at
  ''',
  '''
  INSERT INTO main.diagrams (document_id, page, number, corners, fen, certainty, is_corrected, note, changed_at)
    SELECT document_id, page, number, corners, fen, certainty, is_corrected, note, changed_at
    FROM backup.diagrams WHERE true ORDER BY rowid
    ON CONFLICT (document_id, page, number) DO UPDATE SET corners = excluded.corners, fen = excluded.fen,
      certainty = excluded.certainty, is_corrected = excluded.is_corrected, note = excluded.note,
      changed_at = excluded.changed_at
      WHERE excluded.changed_at > changed_at
  ''',
  '''
  INSERT OR IGNORE INTO main.document_pages (document_id, page, eyes)
    SELECT document_id, page, eyes FROM backup.document_pages
  ''',
];
