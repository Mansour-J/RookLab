import 'package:sqlite3/sqlite3.dart';

/// What somebody wants to play with one side.
typedef RepertoireRow = ({
  String id,
  String name,

  /// `white` or `black`.
  String side,

  /// The moves, with all variations. They say where they begin.
  String pgn,
});

class RepertoireTable {
  RepertoireTable(this._database);

  final Database _database;

  /// The oldest first.
  List<RepertoireRow> readAll() => [
    for (final row in _database.select(
      'SELECT id, name, side, pgn FROM repertoires WHERE pgn IS NOT NULL ORDER BY added_at, rowid',
    ))
      (
        id: row['id'] as String,
        name: row['name'] as String,
        side: row['side'] as String,
        pgn: row['pgn'] as String,
      ),
  ];

  /// Adds it, or changes the one with the same identifier. That also brings back a deleted one.
  void save(RepertoireRow row, {required DateTime now}) => _database.execute(
    'INSERT INTO repertoires (id, name, side, pgn, added_at, changed_at) VALUES (?1, ?2, ?3, ?4, ?5, ?5) '
    'ON CONFLICT (id) DO UPDATE SET name = ?2, side = ?3, pgn = ?4, changed_at = ?5',
    [row.id, row.name, row.side, row.pgn, now.millisecondsSinceEpoch],
  );

  /// Only the moves go. The rest stays, so that an older backup does not bring it back.
  void delete(String id, {required DateTime now}) => _database.execute(
    'UPDATE repertoires SET pgn = NULL, changed_at = ? WHERE id = ?',
    [now.millisecondsSinceEpoch, id],
  );
}
