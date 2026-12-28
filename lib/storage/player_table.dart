import 'dart:typed_data';

import 'package:rooklab/storage/deleted_rows.dart';
import 'package:sqlite3/sqlite3.dart';

/// A player on one of the sites, whose games the user looks at.
typedef PlayerRow = ({
  String site,
  String name,

  /// Whether this is the user.
  bool isUser,
});

class PlayerTable {
  PlayerTable(this._database);

  final Database _database;

  /// The user first, then the players that were looked at last.
  List<PlayerRow> readAll() => [
    for (final row in _database.select(
      'SELECT site, name, is_user FROM players ORDER BY is_user DESC, seen_at DESC, rowid DESC',
    ))
      (site: row['site'] as String, name: row['name'] as String, isUser: row['is_user'] == 1),
  ];

  /// Adds the player, or moves it to the front.
  void see(String site, String name, {required DateTime at}) => _database.execute(
    'INSERT INTO players (site, name, is_user, seen_at) VALUES (?1, ?2, 0, ?3) '
    'ON CONFLICT (site, name) DO UPDATE SET name = ?2, seen_at = ?3',
    [site, name, at.millisecondsSinceEpoch],
  );

  void setIsUser(String site, String name, {required bool isUser}) => _database.execute(
    'UPDATE players SET is_user = ? WHERE site = ? AND name = ?',
    [if (isUser) 1 else 0, site, name],
  );

  Uint8List? readPicture(String site, String name) =>
      _database.select('SELECT picture FROM players WHERE site = ? AND name = ?', [
            site,
            name,
          ]).firstOrNull?['picture']
          as Uint8List?;

  void setPicture(String site, String name, Uint8List? picture) => _database.execute(
    'UPDATE players SET picture = ? WHERE site = ? AND name = ?',
    [picture, site, name],
  );

  /// Returns how to bring the player back.
  void Function() delete(String site, String name) =>
      deleteRows(_database, 'players', 'site = ? AND name = ?', [site, name]);
}
