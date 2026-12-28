import 'package:sqlite3/sqlite3.dart';

/// Deletes the rows of a [table] that [where] is about, and returns how to put them back.
void Function() deleteRows(Database database, String table, String where, List<Object?> values) {
  final rows = database.select('SELECT * FROM $table WHERE $where', values);
  database.execute('DELETE FROM $table WHERE $where', values);
  return () {
    for (final row in rows) {
      // Something may have taken its place meanwhile.
      database.execute(
        'INSERT OR REPLACE INTO $table (${row.keys.join(', ')}) '
        'VALUES (${List.filled(row.length, '?').join(', ')})',
        [...row.values],
      );
    }
  };
}
