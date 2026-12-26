import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/own_puzzles.dart';

void main() {
  late Database database;
  late OwnPuzzleTable table;
  final now = DateTime(2026);

  void addGame(String id) => database.execute(
    'INSERT INTO games (id, pgn, result, moves, added_at, changed_at) '
    "VALUES (?, '1. e4 *', '*', 1, 1, 1)",
    [id],
  );

  setUp(() {
    database = openTemporaryDatabase();
    addTearDown(database.close);
    table = OwnPuzzleTable(database);
    addGame('a');
    addGame('b');
  });

  void find(String game, List<String> ids, {double quality = 50}) => table.setFound(game, 'white', [
    for (final id in ids) ownPuzzle(id, quality: quality),
  ], now: now);

  Map<String, PuzzleStatus> stored() => {
    for (final (:puzzle, origin: _, :status) in table.readAll()) puzzle.id: status,
  };

  test('has the best puzzles first, and knows which games were searched', () {
    find('a', ['good'], quality: 40);
    find('b', ['better'], quality: 60);
    expect(stored().keys, ['better', 'good']);
    final (:puzzle, :origin, :status) = table.readAll().last;
    expect(puzzle, ownPuzzle('good', quality: 40).puzzle);
    expect(origin, (gameId: 'a', side: 'white', ply: 6, played: 'g1f2'));
    expect(status, PuzzleStatus.ready);
    expect(table.readSearched(), {('a', 'white'), ('b', 'white')});
  });

  test('another search keeps decisions and attempts', () {
    find('a', ['open', 'published', 'blocked', 'tried', 'gone']);
    table
      ..setStatus('published', PuzzleStatus.published, now: now)
      ..setStatus('blocked', PuzzleStatus.blocked, now: now);
    TrainingTable(database).addAttempt((
      kind: TrainingKind.ownPuzzle,
      item: 'tried',
      isSolved: true,
      rating: null,
      doneAt: now,
    ), id: '1');
    // The first two are found once more, and with another quality.
    find('a', ['open', 'published', 'new'], quality: 70);
    expect(stored(), {
      'new': PuzzleStatus.ready,
      'open': PuzzleStatus.ready,
      'published': PuzzleStatus.published,
      'blocked': PuzzleStatus.blocked,
      'tried': PuzzleStatus.ready,
    });
    expect(database.select('SELECT id FROM own_puzzles'), hasLength(5));
  });

  test('a puzzle goes with the last of its games, and comes back with it', () {
    find('a', ['both', 'one']);
    find('b', ['both']);
    final games = GameTable(database);
    final deleted = database.select("SELECT * FROM games WHERE id = 'a'");
    expect(deleted, hasLength(1));
    games.delete('a');
    expect(stored().keys, ['both']);
    expect(table.readAll().single.origin.gameId, 'b');
    addGame('a');
    expect(stored().keys, ['both', 'one']);

    games.delete('a');
    table.deleteOrphans();
    addGame('a');
    expect(stored().keys, ['both']);
    expect(table.readSearched(), {('b', 'white')});
  });

  test('a game that is analysed again is searched again', () {
    find('a', ['x']);
    GameTable(database).setAnalysis('a', '{}', whiteAccuracy: 1, blackAccuracy: 1);
    expect(table.readSearched(), isEmpty);
    expect(stored().keys, ['x']);
  });

  test('comes to a database from before, and leaves the rest alone', () {
    final old = sqlite3.openInMemory();
    addTearDown(old.close);
    prepareDatabase(old, upTo: 6);
    old
      ..execute(
        'INSERT INTO games (id, pgn, result, moves, added_at, changed_at) '
        "VALUES ('a', '1. e4 *', '*', 1, 1, 1)",
      )
      ..execute("INSERT INTO attempts VALUES ('t', 'puzzle', 'x', 1, 1500, 5)");
    prepareDatabase(old);
    expect(old.userVersion, databaseVersion);
    expect(OwnPuzzleTable(old).readAll(), isEmpty);
    expect(TrainingTable(old).readAttempts().single.item, 'x');
    expect(TrainingTable(old).readThemes(), isEmpty);
    OwnPuzzleTable(old).setFound('a', 'white', [ownPuzzle('p')], now: now);
    expect(OwnPuzzleTable(old).readAll(), hasLength(1));
  });
}
