import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/book_table.dart';
import 'package:rooklab/storage/bot_game_table.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';
import 'package:rooklab/storage/people_table.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/repertoire_table.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/storage/study_table.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/woodpecker.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/files.dart';
import '../support/own_puzzles.dart';
import '../support/puzzles.dart';
import '../support/spaced.dart';
import '../support/woodpecker.dart';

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

  OwnPuzzleTable get puzzles => OwnPuzzleTable(database);

  /// Finds the puzzles with these names in a game.
  void findPuzzles(String gameId, List<String> ids) =>
      puzzles.setFound(gameId, 'white', ids.map(ownPuzzle), now: DateTime(2026));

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
      ..execute("INSERT INTO attempts VALUES ('t', 'puzzle', 'x', 1, 1500, 5, 'fork pin')")
      ..execute("INSERT INTO players VALUES ('lichess', 'Somebody', 1, 5, x'0102')")
      ..execute("INSERT INTO runs VALUES ('s', 'storm', 9, 1500, 20, 1, 12, 180000, 1, 2, NULL)")
      ..execute("INSERT INTO bot_games VALUES ('a', 'Maia 1500', 'won', 5)");
    old.findPuzzles('a', ['p', 'q']);
    old.puzzles.setStatus('p', PuzzleStatus.blocked, now: DateTime(2026));
    final bytes = old.backup.make();

    final fresh = await _Device.make();
    expect(await fresh.backup.restore(bytes), 2);
    for (final table in [
      ...['games', 'reviews', 'attempts', 'players', 'runs', 'bot_games'],
      ...['own_puzzles', 'own_puzzle_games', 'own_puzzle_searches'],
    ]) {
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

  test('brings books, and how far the user is', () async {
    final now = DateTime(2026);
    const game = (white: 'A', black: null, event: null, date: null, result: null, pgn: '1. e4 *');
    void addBook(_Device device, String id) => BookTable(device.database)
      ..addGames(id, [game, game], number: 1)
      ..add(id, title: id, length: 2, now: now);
    final other = await _Device.make();
    addBook(other, 'a');
    BookTable(other.database)
      ..setPlace('a', 2, '0 0', now: DateTime(2027))
      ..setMarked('a', 2, isMarked: true)
      // Never finished.
      ..addGames('loose', [game], number: 1);
    final bytes = other.backup.make();

    for (final isThere in [false, true]) {
      final fresh = await _Device.make();
      if (isThere) addBook(fresh, 'a');
      await fresh.backup.restore(bytes);
      final table = BookTable(fresh.database);
      expect(table.readAll().single.place, 2);
      expect(table.readGame('a', 2)!.path, '0 0');
      expect(table.readGames('a').map((it) => (it.isRead, it.isMarked)), [
        (false, false),
        (true, true),
      ]);
      expect(fresh.read('SELECT count(*) FROM book_games'), [2]);
    }
  });

  test('puts sets for Woodpecker together', () async {
    final now = DateTime(2026, 5);
    final puzzles = [shortPuzzle('a'), shortPuzzle('b')];
    // The same four sets on both devices.
    void addSets(_Device device, List<Went> cycle, {required DateTime now}) {
      for (final name in ['deleted here', 'deleted there', 'changed there', 'changed here']) {
        addSet(device.database, puzzles, name: name, id: name, cycles: [cycle], now: now);
      }
    }

    final (there, here) = (await _Device.make(), await _Device.make());
    addSets(there, [5, 6], now: now);
    addSets(here, [-7, null], now: now.subtract(const Duration(hours: 1)));
    final (theirs, ours) = (WoodpeckerTable(there.database), WoodpeckerTable(here.database));
    final soon = now.add(const Duration(days: 1));
    final later = now.add(const Duration(days: 2));
    const plan = (cycles: 4, goal: null, breakDays: 2, order: CycleOrder.shuffled);
    addSet(there.database, [shortPuzzle('c')], name: 'only there', id: 'only there', now: now);
    ours
      ..delete('deleted here', now: soon)
      ..change('changed there', name: 'Early', plan: usualPlan, now: soon)
      ..change('changed here', name: 'Late', plan: usualPlan, now: later);
    theirs
      ..delete('deleted there', now: soon)
      ..change('changed there', name: 'Late', plan: plan, now: later)
      ..change('changed here', name: 'Early', plan: plan, now: soon)
      ..endCycle('changed there', 1, now: soon);

    final bytes = there.backup.make();
    for (final _ in ['once', 'twice']) {
      await here.backup.restore(bytes);
      expect(
        {for (final set in ours.readSets()) set.id: (set.name, set.plan, set.size)},
        {
          'changed there': ('Late', plan, 2),
          'changed here': ('Late', usualPlan, 2),
          'only there': ('only there', usualPlan, 1),
        },
      );
      expect(here.read('SELECT count(*) FROM woodpecker_puzzles'), [5]);
      // What was done first counts, and the rest is added.
      final cycle = ours.readCycles().firstWhere((it) => it.setId == 'changed there');
      expect((cycle.solved, cycle.missed, cycle.time), (1, 1, const Duration(seconds: 13)));
      expect(cycle.startedAt, now.subtract(const Duration(hours: 1)));
      expect(cycle.isEnded, isTrue);
    }
  });

  test('puts sets for spaced repetition together', () async {
    final now = DateTime(2026, 5, 20, 12);
    final puzzles = [shortPuzzle('a'), shortPuzzle('b')];
    final (there, here) = (await _Device.make(), await _Device.make());
    for (final name in ['deleted here', 'deleted there', 'changed there', 'changed here']) {
      for (final (device, log) in [
        (there, [knew(9), missed(4)]),
        (here, [knew(9), knew(2)]),
      ]) {
        addSpacedSet(
          device.database,
          puzzles,
          name: name,
          id: name,
          themes: {PuzzleTheme.fork, PuzzleTheme.pin},
          log: {'a': log},
          now: now,
        );
      }
    }
    final (theirs, ours) = (SpacedTable(there.database), SpacedTable(here.database));
    final soon = now.add(const Duration(days: 1));
    final later = now.add(const Duration(days: 2));
    const plan = SpacedPlan(atOnce: 10, daysOff: [7]);
    addSpacedSet(there.database, [shortPuzzle('c')], name: 'New', id: 'only there', now: now);
    ours
      ..delete('deleted here', now: soon)
      ..change('changed there', name: 'Early', plan: const SpacedPlan(), now: soon)
      ..change('changed here', name: 'Late', plan: const SpacedPlan(), now: later);
    theirs
      ..delete('deleted there', now: soon)
      ..change('changed there', name: 'Late', plan: plan, now: later)
      ..change('changed here', name: 'Early', plan: plan, now: soon);

    final bytes = there.backup.make();
    for (final _ in ['once', 'twice']) {
      await here.backup.restore(bytes);
      expect(
        {for (final set in ours.readSets()) set.id: (set.name, set.themes, set.plan)},
        {
          'changed there': ('Late', 'fork pin', plan),
          'changed here': ('Late', 'fork pin', const SpacedPlan()),
          'only there': ('New', null, const SpacedPlan()),
        },
      );
      expect(here.read('SELECT count(*) FROM spaced_puzzles'), [5]);
      // Everything that happened on either device, once, in its order.
      expect(
        [for (final row in ours.readLog('changed there')) (row.at.day, row.event)],
        [(11, SpacedEvent.solved), (16, SpacedEvent.missed), (18, SpacedEvent.solved)],
      );
    }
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

  test('puts puzzles together, and keeps the last decision about each', () async {
    PuzzleStatus status(_Device device, String id) =>
        device.puzzles.readAll().firstWhere((it) => it.puzzle.id == id).status;

    final other = await _Device.make();
    other
      ..addGame('theirs', link: 'https://lichess.org/abcdefgh')
      ..addGame('g', pgn: '1. d4 *')
      ..findPuzzles('theirs', ['earlier', 'later', 'open', 'new']);
    other.puzzles
      ..setStatus('earlier', PuzzleStatus.blocked, now: DateTime(2026, 2))
      ..setStatus('later', PuzzleStatus.blocked, now: DateTime(2026, 4));
    final here = await _Device.make();
    here
      ..addGame('ours', link: 'https://lichess.org/abcdefgh')
      ..findPuzzles('ours', ['earlier', 'later', 'open']);
    for (final id in ['earlier', 'later', 'open']) {
      here.puzzles.setStatus(id, PuzzleStatus.published, now: DateTime(2026, 3));
    }

    await here.backup.restore(other.backup.make());
    expect(status(here, 'earlier'), PuzzleStatus.published);
    expect(status(here, 'later'), PuzzleStatus.blocked);
    // Nobody has decided about it there.
    expect(status(here, 'open'), PuzzleStatus.published);
    expect(status(here, 'new'), PuzzleStatus.ready);
    // The game has another identifier here.
    expect(here.read('SELECT DISTINCT game_id FROM own_puzzle_games'), ['ours']);
    expect(here.puzzles.readSearched(), {('ours', 'white')});
  });

  test('searches a game again if its later analysis comes from elsewhere', () async {
    final other = await _Device.make();
    other
      ..addGame('newer', changedAt: 9)
      ..addGame('older', pgn: '1. d4 *', changedAt: 2)
      ..findPuzzles('older', []);
    final here = await _Device.make();
    here
      ..addGame('newer', changedAt: 5)
      ..addGame('older', pgn: '1. d4 *', changedAt: 5)
      ..findPuzzles('newer', []);
    await here.backup.restore(other.backup.make());
    expect(here.puzzles.readSearched(), isEmpty);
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

  test('leaves out what is only about this device, and never changes it', () async {
    const here = {
      'engine.threads': '6',
      'engine.memory': '2048',
      'engine.tablebases': 'D:/tablebases',
      'engine.own': '{"path":"D:/engine.exe","name":"Engine","computer":"here"}',
    };
    final device = await _Device.make({...here, 'engine.lines': '5'});
    final path = '${useTemporaryFolder().path}/backup.db';
    File(path).writeAsBytesSync(gzip.decode(device.backup.make()));
    final file = sqlite3.open(path);
    expect(file.select('SELECT name, value FROM settings').rows, [
      ['engine.lines', '5'],
    ]);

    // Not even if somebody has put it in, which could be to make the app start a program.
    for (final MapEntry(:key, :value) in here.entries) {
      file.execute('INSERT INTO settings VALUES (?, ?)', [key, '$value elsewhere']);
    }
    file.close();
    final bytes = Uint8List.fromList(gzip.encode(File(path).readAsBytesSync()));
    await device.backup.restore(bytes);
    final preferences = device.container.read(preferencesProvider);
    expect({for (final key in here.keys) key: preferences.getString(key)}, here);

    final fresh = await _Device.make();
    await fresh.backup.restore(bytes);
    expect(fresh.container.read(preferencesProvider).keys, {'engine.lines'});
  });

  test('the depth for games from version 1.9.0 counts again, whatever was chosen since', () async {
    final old = await _Device.make({'engine.gameDepth': '12'});
    final bytes = old.backup.make();
    final here = await _Device.make({
      'engine.gameDepth': '16',
      'engine.reportKind': 'deep',
      'engine.quickLimit': 'nodes 500000',
      'engine.lines': '5',
    });
    await here.backup.restore(bytes);
    final preferences = here.container.read(preferencesProvider);
    expect(preferences.getString('engine.gameDepth'), '12');
    expect(preferences.keys, {'engine.gameDepth', 'engine.lines'});

    // A newer backup has both.
    final newer = await _Device.make({'engine.gameDepth': '12', 'engine.reportKind': 'deep'});
    await here.backup.restore(newer.backup.make());
    expect(here.container.read(preferencesProvider).getString('engine.reportKind'), 'deep');
  });

  test('keeps the last decision about whose accounts belong together', () async {
    final here = await _Device.make();
    final there = await _Device.make();
    void set(_Device device, String name, String? person, int time) => PeopleTable(
      device.database,
    ).set([(site: 'lichess', name: name)], person, at: DateTime.fromMillisecondsSinceEpoch(time));
    set(here, 'Ada', 'one', 1);
    set(here, 'Bob', 'one', 5);
    set(there, 'ada', null, 3);
    set(there, 'bob', null, 3);
    set(there, 'Cleo', 'two', 3);
    await here.backup.restore(there.backup.make());
    expect(PeopleTable(here.database).readAll(), [
      (site: 'lichess', name: 'Bob', person: 'one'),
      (site: 'lichess', name: 'Cleo', person: 'two'),
    ]);
  });

  test('keeps the later version of a repertoire, and what was deleted later', () async {
    final here = await _Device.make();
    final there = await _Device.make();
    void save(_Device device, String id, String pgn, int time) => RepertoireTable(device.database)
        .save((
          id: id,
          name: id,
          side: 'white',
          pgn: pgn,
        ), now: DateTime.fromMillisecondsSinceEpoch(time));
    void delete(_Device device, String id, int time) =>
        RepertoireTable(device.database).delete(id, now: DateTime.fromMillisecondsSinceEpoch(time));
    save(here, 'older here', '1. e4 *', 1);
    save(there, 'older here', '1. d4 *', 2);
    save(here, 'newer here', '1. e4 *', 2);
    save(there, 'newer here', '1. d4 *', 1);
    save(here, 'deleted there', '1. e4 *', 1);
    save(there, 'deleted there', '1. e4 *', 1);
    delete(there, 'deleted there', 2);
    save(here, 'deleted here', '1. e4 *', 1);
    save(there, 'deleted here', '1. e4 *', 1);
    delete(here, 'deleted here', 2);
    save(there, 'only there', '1. c4 *', 1);

    const all = {'older here': '1. d4 *', 'newer here': '1. e4 *', 'only there': '1. c4 *'};
    Map<String, String> readAll(_Device device) => {
      for (final row in RepertoireTable(device.database).readAll()) row.id: row.pgn,
    };
    final fromHere = here.backup.make();
    await here.backup.restore(there.backup.make());
    expect(readAll(here), all);
    await there.backup.restore(fromHere);
    expect(readAll(there), all);
  });

  test('puts studies and folders together, and keeps what was changed or deleted later', () async {
    final here = await _Device.make();
    final there = await _Device.make();
    DateTime at(int time) => DateTime.fromMillisecondsSinceEpoch(time);
    void save(_Device device, String id, String name, int time) => StudyTable(device.database)
        .save((
          id: id,
          folder: 'folder',
          name: name,
          side: 'white',
          pgn: '1. e4 *',
          tags: 'one\ntwo',
          cards: null,
          goal: null,
          addedAt: at(1),
          openedAt: null,
        ), now: at(time));
    save(here, 'older here', 'here', 1);
    save(there, 'older here', 'there', 2);
    save(here, 'newer here', 'here', 2);
    save(there, 'newer here', 'there', 1);
    save(here, 'deleted there', 'here', 1);
    save(there, 'deleted there', 'there', 1);
    StudyTable(there.database).delete('deleted there', now: at(2));
    save(there, 'only there', 'there', 1);
    StudyTable(here.database)
      ..saveFolder((id: 'folder', parent: null, name: 'Here'), now: at(2))
      ..saveFolder((id: 'gone', parent: null, name: 'Gone'), now: at(1));
    StudyTable(there.database)
      ..saveFolder((id: 'folder', parent: null, name: 'There'), now: at(1))
      ..saveFolder((id: 'gone', parent: null, name: 'Gone'), now: at(1))
      ..deleteFolder('gone', now: at(2));
    for (final (device, time) in [(here, 5), (there, 5), (there, 6)]) {
      device.database.execute(
        "INSERT INTO study_log (study_id, card, event, done_at) VALUES ('only there', '', 'solved', ?)",
        [time],
      );
    }

    void check(_Device device) {
      final table = StudyTable(device.database);
      expect(
        {for (final row in table.readAll()) row.id: row.name},
        {'older here': 'there', 'newer here': 'here', 'only there': 'there'},
      );
      expect(table.readAll().first.tags, 'one\ntwo');
      expect(table.readFolders(), [(id: 'folder', parent: null, name: 'Here')]);
      expect(device.database.select('SELECT done_at FROM study_log ORDER BY done_at').rows, [
        [5],
        [6],
      ]);
    }

    final fromHere = here.backup.make();
    await here.backup.restore(there.backup.make());
    check(here);
    await there.backup.restore(fromHere);
    check(there);
  });

  test('brings the diagrams and notes of a book', () async {
    final here = await _Device.make();
    final there = await _Device.make();
    void add(_Device device, {required String? note, required int time}) {
      device.database
        ..execute(
          'INSERT INTO documents (id, title, format, pages, place, added_at, changed_at) '
          "VALUES ('book', 'Endings', 'pdf', 9, ?1, 1, ?1)",
          [time],
        )
        ..execute("INSERT INTO document_pages (document_id, page, eyes) VALUES ('book', ?, 1)", [
          time,
        ])
        ..execute(
          'INSERT INTO diagrams (document_id, page, number, corners, fen, certainty, note, changed_at) '
          "VALUES ('book', 3, 0, '0 0 1 0 1 1 0 1', '8/8/8/8/8/8/8/8', 0.9, ?, ?)",
          [note, time],
        );
    }

    add(here, note: null, time: 1);
    add(there, note: 'Remember this', time: 2);
    await here.backup.restore(there.backup.make());
    expect(here.database.select('SELECT place FROM documents').single['place'], 2);
    expect(here.database.select('SELECT note FROM diagrams').single['note'], 'Remember this');
    expect(here.database.select('SELECT page FROM document_pages'), hasLength(2));
  });

  test('counts each game against a bot once', () async {
    const wonAgainstMaia =
        'INSERT INTO games (id, pgn, white, black, event, result, moves, side, added_at, changed_at) '
        "VALUES (?, '1. e4 1-0', 'You', 'Maia 1500', 'RookLab', '1-0', 1, 'white', 1, 1)";
    // Version 1.8.0 had no records.
    final bytes = _file(
      (file) => prepareDatabase(file, upTo: 8)
        ..execute('CREATE TABLE settings (name TEXT, value TEXT)')
        ..execute(wonAgainstMaia, ['a']),
    );
    // Here the same game can have come from somewhere else, and so have another identifier.
    for (final id in [null, 'a', 'b']) {
      final here = await _Device.make();
      final table = BotGameTable(here.database);
      if (id != null) {
        here.database.execute(wonAgainstMaia, [id]);
        table.add(id, bot: 'Maia 1500', outcome: BotGameOutcome.won, playedAt: DateTime(2026));
      }
      for (var time = 0; time < 2; time++) {
        expect(await here.backup.restore(bytes), id == null && time == 0 ? 1 : 0);
        expect(table.readAll(), {'Maia 1500': (won: 1, drawn: 0, lost: 0)}, reason: id);
      }
    }
  });
}
