import 'package:sqlite3/sqlite3.dart';

/// When the user first did something that is kept: a game, a book or a result. Null if there is none.
DateTime? readFirstUse(Database database) {
  final first =
      database.select('''
    SELECT min(at) AS first FROM (
      SELECT min(added_at) AS at FROM games
      UNION ALL SELECT min(added_at) FROM books
      UNION ALL SELECT min(done_at) FROM attempts
      UNION ALL SELECT min(started_at) FROM runs)
  ''').single['first']
          as int?;
  return first == null ? null : DateTime.fromMillisecondsSinceEpoch(first);
}
