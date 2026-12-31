import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/puzzles.dart';
import '../support/woodpecker.dart';

void main() {
  late Database database;
  late WoodpeckerTable table;
  final now = DateTime(2026, 12, 31, 12);
  final puzzles = [shortPuzzle('a', rating: 900), longPuzzle('b', rating: 1200)];

  setUp(() {
    database = openTemporaryDatabase();
    table = WoodpeckerTable(database);
  });
  tearDown(() => database.close());

  test('keeps a set with its puzzles as they were', () {
    const plan = (cycles: 5, goal: null, breakDays: 3, order: CycleOrder.hardestFirst);
    final id = addSet(
      database,
      puzzles,
      themes: {PuzzleTheme.pin, PuzzleTheme.fork},
      plan: plan,
      now: now,
    );
    expect(table.readSets().single, (
      id: id,
      name: 'Forks',
      themes: 'fork pin',
      plan: plan,
      size: 2,
      lowest: 900,
      highest: 1200,
    ));
    final read = table.readPuzzles(id).map(Puzzle.fromRow).toList();
    for (final (index, puzzle) in read.indexed) {
      final original = puzzles[index];
      expect(puzzle.id, original.id);
      expect(puzzle.rating, original.rating);
      expect(puzzle.themes, original.themes);
      expect(puzzle.start().line, original.start().line);
      expect(puzzle.start().game.position.fen, original.start().game.position.fen);
    }
    expect(table.readNames(), {'a', 'b'});
    expect(table.readCycles(), isEmpty);
  });

  test('the oldest set comes first, whatever changes later', () {
    final first = addSet(database, puzzles, name: 'First', now: now);
    addSet(database, puzzles, name: 'Second', now: now);
    table.change(
      first,
      name: 'Renamed',
      plan: (cycles: 3, goal: 80, breakDays: 0, order: CycleOrder.shuffled),
      now: now.add(const Duration(days: 1)),
    );
    expect(table.readSets().map((set) => set.name), ['Renamed', 'Second']);
    expect(table.readSets().first.plan, (
      cycles: 3,
      goal: 80,
      breakDays: 0,
      order: CycleOrder.shuffled,
    ));
  });

  test('a cycle begins with its first puzzle, and each of them counts once', () {
    final id = addSet(database, puzzles, now: now);
    void add(String puzzle, {required bool isSolved, required int seconds, required int minute}) =>
        table.addAttempt(
          id,
          (cycle: 1, puzzle: puzzle, isSolved: isSolved, time: Duration(seconds: seconds)),
          startedAt: now.add(Duration(minutes: minute)),
          now: now.add(Duration(minutes: minute + 1)),
        );
    add('a', isSolved: false, seconds: 10, minute: 0);
    // The same again, for example after a double tap. The first one counts.
    add('a', isSolved: true, seconds: 1, minute: 5);
    add('b', isSolved: true, seconds: 20, minute: 10);
    expect(table.readCycles().single, (
      setId: id,
      number: 1,
      solved: 1,
      missed: 1,
      time: const Duration(seconds: 30),
      startedAt: now,
      lastAt: now.add(const Duration(minutes: 11)),
      isEnded: false,
    ));
    expect(table.readAttempts(id), const <CycleAttemptRow>[
      (cycle: 1, puzzle: 'a', isSolved: false, time: Duration(seconds: 10)),
      (cycle: 1, puzzle: 'b', isSolved: true, time: Duration(seconds: 20)),
    ]);

    table.endCycle(id, 1, now: now);
    expect(table.readCycles().single.isEnded, isTrue);
  });

  test('a deleted set is gone, its days stay, and it can come back', () {
    final id = addSet(
      database,
      puzzles,
      cycles: [
        [3, -4],
      ],
      now: now,
    );
    final other = addSet(database, [shortPuzzle('c')], name: 'Other', now: now);
    final restore = table.delete(id, now: now);
    expect(table.readSets().map((set) => set.id), [other]);
    expect(table.readCycles(), isEmpty);
    expect(table.readPuzzles(id), isEmpty);
    // They may be in the next set again.
    expect(table.readNames(), {'c'});
    expect(table.readTimes(), [(at: now, count: 2, solved: 1)]);

    restore();
    expect(table.readSets().map((set) => set.id), [id, other]);
    expect(table.readPuzzles(id).map((puzzle) => puzzle.id), ['a', 'b']);
    expect(table.readCycles().single.solved, 1);
  });

  test('counts what was done in every quarter of an hour', () {
    final id = addSet(database, puzzles, now: now);
    for (final (cycle, minutes) in [(1, 1), (2, 14), (3, 16)]) {
      final at = now.add(Duration(minutes: minutes));
      table.addAttempt(
        id,
        (cycle: cycle, puzzle: 'a', isSolved: cycle > 1, time: const Duration(seconds: 1)),
        startedAt: at,
        now: at,
      );
    }
    expect(table.readTimes(), [
      (at: now, count: 2, solved: 1),
      (at: now.add(const Duration(minutes: 15)), count: 1, solved: 1),
    ]);
  });

  test('comes to a database from before, and leaves the rest alone', () {
    final old = sqlite3.openInMemory();
    addTearDown(old.close);
    prepareDatabase(old, upTo: 11);
    old.execute("INSERT INTO attempts VALUES ('t', 'puzzle', 'x', 1, 1500, 5, NULL)");
    prepareDatabase(old);
    expect(old.userVersion, databaseVersion);
    expect(TrainingTable(old).readAttempts().single.item, 'x');
    addSet(old, puzzles, now: now);
    expect(WoodpeckerTable(old).readSets(), hasLength(1));
  });
}
