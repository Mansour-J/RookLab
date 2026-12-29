import 'package:rooklab/storage/database.dart';
import 'package:sqlite3/sqlite3.dart';

/// An account on one of the sites, and the person whom it belongs to.
typedef PersonRow = ({String site, String name, String person});

class PeopleTable {
  PeopleTable(this._database);

  final Database _database;

  /// Only the accounts that belong to somebody.
  List<PersonRow> readAll() => [
    for (final row in _database.select(
      'SELECT site, name, person FROM people WHERE person IS NOT NULL ORDER BY rowid',
    ))
      (
        site: row['site'] as String,
        name: row['name'] as String,
        person: row['person'] as String,
      ),
  ];

  /// Without a [person] the accounts belong to nobody in particular.
  void set(
    Iterable<({String site, String name})> accounts,
    String? person, {
    required DateTime at,
  }) => _database.inTransaction(() {
    for (final (:site, :name) in accounts) {
      _database.execute(
        'INSERT INTO people (site, name, person, changed_at) VALUES (?1, ?2, ?3, ?4) '
        'ON CONFLICT (site, name) DO UPDATE SET person = ?3, changed_at = ?4',
        [site, name, person, at.millisecondsSinceEpoch],
      );
    }
  });
}
