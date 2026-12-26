import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqlite3/sqlite3.dart';

/// A device with the app on it.
class _Device {
  _Device(this.database, this.container);

  static Future<_Device> make([Map<String, Object> settings = const {}]) async {
    SharedPreferencesAsyncPlatform.instance = InMemorySharedPreferencesAsync.withData(settings);
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
    final preferences = await openPreferences();
    final database = openTemporaryDatabase();
    addTearDown(database.close);
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        preferencesProvider.overrideWithValue(preferences),
      ],
    );
    addTearDown(container.dispose);
    return _Device(database, container);
  }

  final Database database;
  final ProviderContainer container;

  Backup get backup => container.read(backupProvider);

  void addGame(
    String id, {
    String pgn = '1. e4 *',
    String? link,
    String? side,
    int changedAt = 1,
  }) => database.execute(
    'INSERT INTO games (id, pgn, result, moves, side, link, added_at, changed_at) '
    "VALUES (?, ?, '*', 1, ?, ?, 1, ?)",
    [id, pgn, side, link, changedAt],
  );

  void addReview(String id, {String? gameId, int level = 0, int changedAt = 1}) => database.execute(
    'INSERT INTO reviews (id, kind, item, game_id, level, added_at, changed_at) '
    "VALUES (?, 'mistake', '7', ?, ?, 1, ?)",
    [id, gameId, level, changedAt],
  );

  List<Object?> read(String sql) => [for (final row in database.select(sql)) row.values.single];
}

Uint8List _file(void Function(Database file) fill) {
  final folder = Directory.systemTemp.createTempSync('rooklab-test');
  addTearDown(() => folder.deleteSync(recursive: true));
  final path = '${folder.path}/file.db';
  final file = sqlite3.open(path);
  fill(file);
  file.close();
  return Uint8List.fromList(gzip.encode(File(path).readAsBytesSync()));
}

void main() {
  test('brings everything to an empty device', () async {
    final old = await _Device.make({'appearance.colors': 'blue'});
    old
      ..addGame('a', side: 'white')
      ..addGame('b', pgn: '1. d4 *')
      ..addReview('r', gameId: 'a', level: 2);
    old.database
      ..execute("INSERT INTO attempts VALUES ('t', 'puzzle', 'x', 1, 1500, 5)")
      ..execute("INSERT INTO players VALUES ('lichess', 'Somebody', 1, 5, x'0102')")
      ..execute("INSERT INTO runs VALUES ('s', 'storm', 9, 1500, 20, 1, 12, 180000, 1, 2, NULL)");
    final bytes = old.backup.make();

    final fresh = await _Device.make();
    expect(await fresh.backup.restore(bytes), 2);
    for (final table in ['games', 'reviews', 'attempts', 'players', 'runs']) {
      expect(
        fresh.database.select('SELECT * FROM $table').rows,
        old.database.select('SELECT * FROM $table').rows,
        reason: table,
      );
    }
    expect(fresh.container.read(preferencesProvider).getString('appearance.colors'), 'blue');
    expect(fresh.container.read(restoredProvider), 1);
    // Once more changes nothing.
    expect(await fresh.backup.restore(bytes), 0);
    expect(fresh.read('SELECT count(*) FROM attempts'), [1]);
  });

  test('a streak cannot go on somewhere else, and nothing puts it back', () async {
    void addRun(_Device device, {required int score, required int changedAt}) =>
        device.database.execute(
          "INSERT INTO runs VALUES ('s', 'streak', ?, 0, 0, 0, NULL, NULL, 1, ?, 'open')",
          [score, changedAt],
        );
    final other = await _Device.make();
    addRun(other, score: 5, changedAt: 5);
    final bytes = other.backup.make();

    final fresh = await _Device.make();
    await fresh.backup.restore(bytes);
    expect(fresh.read('SELECT score FROM runs'), [5]);
    expect(fresh.read('SELECT open FROM runs'), [null]);

    final further = await _Device.make();
    addRun(further, score: 7, changedAt: 7);
    await further.backup.restore(bytes);
    expect(further.read('SELECT score FROM runs'), [7]);
    expect(further.read('SELECT open FROM runs'), ['open']);
  });

  test('keeps what was changed last, and what only this device has', () async {
    final other = await _Device.make();
    other
      ..addGame('newer', side: 'white', changedAt: 9)
      ..addGame('older', pgn: '1. d4 *', side: 'white', changedAt: 2)
      ..addReview('r1', gameId: 'newer', level: 3, changedAt: 9)
      ..addReview('r2', gameId: 'older', level: 3, changedAt: 2);
    final bytes = other.backup.make();

    final here = await _Device.make();
    here
      ..addGame('newer', side: 'black', changedAt: 5)
      ..addGame('older', pgn: '1. d4 *', side: 'black', changedAt: 5)
      ..addGame('own', pgn: '1. c4 *')
      ..addReview('r3', gameId: 'newer', level: 1, changedAt: 5)
      ..addReview('r4', gameId: 'older', level: 1, changedAt: 5);
    expect(await here.backup.restore(bytes), 0);
    expect(here.read('SELECT side FROM games ORDER BY id'), ['white', 'black', null]);
    expect(here.read('SELECT level FROM reviews ORDER BY game_id'), [3, 1]);
  });

  test('knows the same game under another identifier', () async {
    final other = await _Device.make();
    other
      ..addGame('theirs', pgn: '1. e4 {a} *', link: 'https://lichess.org/abcdefgh', changedAt: 9)
      ..addGame('copy', pgn: '1. d4 *')
      ..addReview('r', gameId: 'theirs');
    final here = await _Device.make();
    here
      ..addGame('ours', link: 'https://lichess.org/abcdefgh')
      ..addGame('same', pgn: '1. d4 *');
    expect(await here.backup.restore(other.backup.make()), 0);
    expect(here.read('SELECT id FROM games ORDER BY id'), ['ours', 'same']);
    expect(here.read("SELECT pgn FROM games WHERE id = 'ours'"), ['1. e4 {a} *']);
    expect(here.read('SELECT game_id FROM reviews'), ['ours']);
  });

  test('refuses anything else, and changes nothing', () async {
    final here = await _Device.make();
    here.addGame('a');
    final good = here.backup.make();
    final damaged = Uint8List.fromList(
      gzip.encode(Uint8List.fromList(gzip.decode(good))..fillRange(4096, 12288, 7)),
    );
    for (final (name, bytes) in [
      ('text', utf8.encode('1. e4 *')),
      ('nothing', Uint8List(0)),
      ('compressed text', Uint8List.fromList(gzip.encode(utf8.encode('1. e4 *')))),
      ('half a file', good.sublist(0, good.length ~/ 2)),
      ('a damaged file', damaged),
      ('another database', _file((file) => file.execute('CREATE TABLE games (id TEXT)'))),
      (
        'the right names only',
        _file(
          (file) => file
            ..execute('CREATE TABLE games (id TEXT)')
            ..execute('CREATE TABLE settings (name TEXT, value TEXT)')
            ..userVersion = databaseVersion,
        ),
      ),
      (
        'a trigger',
        _file(
          (file) => prepareDatabase(file)
            ..execute('CREATE TABLE settings (name TEXT, value TEXT)')
            ..execute('CREATE TRIGGER t AFTER UPDATE ON games BEGIN DELETE FROM games; END'),
        ),
      ),
    ]) {
      await expectLater(here.backup.restore(bytes), throwsA(isA<NotABackup>()), reason: name);
    }
    await expectLater(
      here.backup.restore(
        _file(
          (file) => prepareDatabase(file)
            ..execute('CREATE TABLE settings (name TEXT, value TEXT)')
            ..userVersion = databaseVersion + 1,
        ),
      ),
      throwsA(isA<NewerBackup>()),
    );
    expect(here.read('SELECT id FROM games'), ['a']);
    expect(here.container.read(restoredProvider), 0);
    // It is still possible to restore a good one.
    expect(await here.backup.restore(good), 0);
  });

  test('takes a backup from an older version', () async {
    final here = await _Device.make();
    final bytes = _file(
      (file) => prepareDatabase(file, upTo: 1)
        ..execute('CREATE TABLE settings (name TEXT, value TEXT)')
        ..execute(
          'INSERT INTO games (id, pgn, result, moves, added_at, changed_at) '
          "VALUES ('a', '1. e4 *', '*', 1, 1, 1)",
        ),
    );
    expect(await here.backup.restore(bytes), 1);
  });
}
