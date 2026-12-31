import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/puzzles.dart';
import '../support/spaced.dart';

void main() {
  late Database database;
  late SpacedTable table;
  final now = DateTime(2026, 12, 31, 12);
  final puzzles = [shortPuzzle('a', rating: 900), longPuzzle('b', rating: 1200)];

  /// Different from the usual in everything.
  const other = SpacedPlan(
    atOnce: 10,
    inOneGo: 5,
    recall: 90,
    daysOff: [DateTime.saturday, DateTime.sunday],
    order: DueOrder.shuffled,
    newPlace: NewPlace.between,
    quick: 5,
    slow: 90,
    limit: 120,
    longest: 365,
    slips: 4,
    leavesOut: true,
  );

  setUp(() {
    database = openTemporaryDatabase();
    table = SpacedTable(database);
  });
  tearDown(() => database.close());

  group('a plan', () {
    test('is the same after it was stored', () {
      for (final plan in [const SpacedPlan(), other]) {
        expect(SpacedPlan.parse('$plan'), plan);
        expect(SpacedPlan.parse('$plan').hashCode, plan.hashCode);
      }
      expect(other, isNot(const SpacedPlan()));
    });

    test('is as usual where nobody can read it', () {
      for (final text in ['', '[]', 'null', '{', '{"recall": "a lot", "atOnce": -3, "limit": 0}']) {
        expect(SpacedPlan.parse(text), const SpacedPlan(), reason: text);
      }
      final plan = SpacedPlan.parse(
        '{"recall": 3, "daysOff": [9, 6, "x"], "order": "new", "a": 1}',
      );
      expect(plan, const SpacedPlan(recall: 70, daysOff: [6]));
    });

    test('changes only in what is said', () {
      expect(const SpacedPlan().change(), const SpacedPlan());
      expect(other.change(limit: (null,), longest: (null,)).limit, isNull);
      expect(other.change(limit: (null,), longest: (null,)).longest, isNull);
      expect(other.change(atOnce: 20).limit, 120);
    });
  });

  test('keeps a set with its puzzles as they were', () {
    final id = addSpacedSet(
      database,
      puzzles,
      themes: {PuzzleTheme.pin, PuzzleTheme.fork},
      plan: other,
      now: now,
    );
    expect(table.readSets().single, (id: id, name: 'Forks', themes: 'fork pin', plan: other));
    final read = table.readPuzzles(id).map(Puzzle.fromRow).toList();
    expect([for (final it in read) (it.id, it.rating)], [('a', 900), ('b', 1200)]);
    expect(read.last.start().line, puzzles.last.start().line);
    expect(table.readNames(), {'a', 'b'});
    expect(table.readLog(id), isEmpty);
  });

  test('the oldest set comes first, whatever changes later', () {
    final first = addSpacedSet(database, puzzles, name: 'First', now: now);
    addSpacedSet(database, puzzles, name: 'Second', now: now);
    table.change(first, name: 'Renamed', plan: other, now: now.add(const Duration(days: 1)));
    expect(table.readSets().map((set) => set.name), ['Renamed', 'Second']);
    expect(table.readSets().first.plan, other);
  });

  test('remembers all that happened, in its order, and takes back what was a mistake', () {
    final id = addSpacedSet(database, puzzles, now: now);
    SpacedLogRow row(String puzzle, SpacedEvent event, int minute) => (
      puzzle: puzzle,
      event: event,
      time: Duration(milliseconds: 1500 * minute),
      at: now.add(Duration(minutes: minute)),
    );
    final rows = [
      row('b', SpacedEvent.missed, 1),
      row('a', SpacedEvent.quick, 2),
      row('b', SpacedEvent.paused, 3),
      row('b', SpacedEvent.resumed, 3),
    ];
    for (final index in [1, 0, 2, 3, 3]) {
      table.addEvent(id, rows[index]);
    }
    expect(table.readLog(id), rows);
    // Whatever a newer version writes there, it does not stop this one.
    database.execute("INSERT INTO spaced_log VALUES (?, 'a', 'unheard-of', 0, 0)", [id]);
    expect(table.readLog(id), rows);
    // Only the answers are something that was done. Those of a puzzle that was left out are none.
    expect(table.readTimes().fold(0, (sum, it) => sum + it.count), 3);
    expect(table.readTimes().fold(0, (sum, it) => sum + it.solved), 2);

    table.removeEvent(id, rows.last);
    expect(table.readLog(id), rows.sublist(0, 3));
  });

  test('a deleted set is gone, its days stay, and it can come back', () {
    final id = addSpacedSet(
      database,
      puzzles,
      log: {
        'a': [knew(0)],
      },
      now: now,
    );
    final second = addSpacedSet(database, [shortPuzzle('c')], name: 'Other', now: now);
    final restore = table.delete(id, now: now);
    expect(table.readSets().map((set) => set.id), [second]);
    expect(table.readPuzzles(id), isEmpty);
    expect(table.readNames(), {'c'});
    expect(table.readTimes(), [(at: now, count: 1, solved: 1)]);

    restore();
    expect(table.readSets().map((set) => set.id), [id, second]);
    expect(table.readPuzzles(id).map((puzzle) => puzzle.id), ['a', 'b']);
    expect(table.readLog(id), hasLength(1));
  });

  test('comes to a database from before, and leaves the rest alone', () {
    final old = sqlite3.openInMemory();
    addTearDown(old.close);
    prepareDatabase(old, upTo: 12);
    old.execute("INSERT INTO attempts VALUES ('t', 'puzzle', 'x', 1, 1500, 5, NULL)");
    prepareDatabase(old);
    expect(old.userVersion, databaseVersion);
    expect(TrainingTable(old).readAttempts().single.item, 'x');
    addSpacedSet(old, puzzles, now: now);
    expect(SpacedTable(old).readSets(), hasLength(1));
  });
}
