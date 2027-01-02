import 'package:rooklab/storage/database.dart';
import 'package:sqlite3/sqlite3.dart';

/// A file with games that the user reads like a book.
typedef BookRow = ({
  String id,
  String title,

  /// How many games there are.
  int length,

  /// How many of them the user has opened.
  int read,

  /// The number of the game that was open last. The first is 1. Null if the book was never opened.
  int? place,

  /// When it was opened last, or added if it never was.
  DateTime usedAt,
  bool isPinned,
});

/// What the contents of a book show about a game.
typedef BookGameRow = ({
  int number,
  String? white,
  String? black,
  String? event,
  String? date,

  /// As in PGN.
  String? result,
  bool isRead,
  bool isMarked,
});

/// A game that is to be stored.
typedef NewBookGame = ({
  String? white,
  String? black,
  String? event,
  String? date,
  String? result,
  String pgn,
});

/// The books in the database.
class BookTable {
  BookTable(this._database);

  final Database _database;

  /// The one that was read last comes first.
  List<BookRow> readAll() => [
    for (final row in _database.select(
      'SELECT id, title, length, place, is_pinned, ifnull(opened_at, added_at) AS used_at, '
      '(SELECT count(*) FROM book_games WHERE book_id = id AND read_at IS NOT NULL) AS read '
      'FROM books ORDER BY used_at DESC, books.rowid DESC',
    ))
      (
        id: row['id'] as String,
        title: row['title'] as String,
        length: row['length'] as int,
        read: row['read'] as int,
        place: row['place'] as int?,
        usedAt: DateTime.fromMillisecondsSinceEpoch(row['used_at'] as int),
        isPinned: row['is_pinned'] == 1,
      ),
  ];

  /// The same book, if it was added before.
  String? find({required int length, required String first, required String last}) =>
      _database.select(
            'SELECT id FROM books WHERE length = ?1 '
            'AND (SELECT pgn FROM book_games WHERE book_id = id AND number = 1) = ?2 '
            'AND (SELECT pgn FROM book_games WHERE book_id = id AND number = ?1) = ?3',
            [length, first, last],
          ).firstOrNull?['id']
          as String?;

  /// Stores some games of a book that is not there yet, beginning with [number].
  void addGames(String bookId, List<NewBookGame> games, {required int number}) =>
      _database.inTransaction(() {
        final statement = _database.prepare(
          'INSERT INTO book_games (book_id, number, white, black, event, date, result, pgn) '
          'VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
        );
        try {
          for (final (index, game) in games.indexed) {
            statement.execute([
              bookId,
              number + index,
              game.white,
              game.black,
              game.event,
              game.date,
              game.result,
              game.pgn,
            ]);
          }
        } finally {
          statement.close();
        }
      });

  /// Makes a book of the games that were stored for it.
  void add(String id, {required String title, required int length, required DateTime now}) {
    final time = now.millisecondsSinceEpoch;
    _database.execute(
      'INSERT INTO books (id, title, length, added_at, changed_at) VALUES (?, ?, ?, ?, ?)',
      [id, title, length, time, time],
    );
  }

  /// Removes games of books that were never finished, say because the app was closed meanwhile.
  void removeLoose() =>
      _database.execute('DELETE FROM book_games WHERE book_id NOT IN (SELECT id FROM books)');

  void rename(String id, String title, {required DateTime now}) => _database.execute(
    'UPDATE books SET title = ?, changed_at = ? WHERE id = ?',
    [title, now.millisecondsSinceEpoch, id],
  );

  void setPinned(String id, {required bool isPinned, required DateTime now}) => _database.execute(
    'UPDATE books SET is_pinned = ?, changed_at = ? WHERE id = ?',
    [isPinned ? 1 : 0, now.millisecondsSinceEpoch, id],
  );

  void delete(String id) => _database.inTransaction(() {
    _database
      ..execute('DELETE FROM books WHERE id = ?', [id])
      ..execute('DELETE FROM book_games WHERE book_id = ?', [id]);
  });

  List<BookGameRow> readGames(String id) => [
    for (final row in _database.select(
      'SELECT number, white, black, event, date, result, read_at IS NOT NULL AS is_read, is_marked '
      'FROM book_games WHERE book_id = ? ORDER BY number',
      [id],
    ))
      (
        number: row['number'] as int,
        white: row['white'] as String?,
        black: row['black'] as String?,
        event: row['event'] as String?,
        date: row['date'] as String?,
        result: row['result'] as String?,
        isRead: row['is_read'] == 1,
        isMarked: row['is_marked'] == 1,
      ),
  ];

  /// The text of a game, and where it was left: see `Game.path`.
  ({String pgn, String? path})? readGame(String id, int number) => switch (_database.select(
    'SELECT pgn, path FROM book_games WHERE book_id = ? AND number = ?',
    [id, number],
  )) {
    [final row] => (pgn: row['pgn'] as String, path: row['path'] as String?),
    _ => null,
  };

  /// The texts of the games that begin with a position of their own, by their numbers.
  Map<int, String> readPositions(String id) => {
    for (final row in _database.select(
      "SELECT number, pgn FROM book_games WHERE book_id = ? AND instr(pgn, '[FEN \"') ORDER BY number",
      [id],
    ))
      row['number'] as int: row['pgn'] as String,
  };

  /// Remembers that the user is at [path] in a game.
  void setPlace(String id, int number, String path, {required DateTime now}) {
    final time = now.millisecondsSinceEpoch;
    _database.inTransaction(() {
      _database
        ..execute('UPDATE books SET place = ?, opened_at = ?, changed_at = ? WHERE id = ?', [
          number,
          time,
          time,
          id,
        ])
        ..execute('UPDATE book_games SET path = ?, read_at = ? WHERE book_id = ? AND number = ?', [
          path,
          time,
          id,
          number,
        ]);
    });
  }

  void setMarked(String id, int number, {required bool isMarked}) => _database.execute(
    'UPDATE book_games SET is_marked = ? WHERE book_id = ? AND number = ?',
    [isMarked ? 1 : 0, id, number],
  );
}
