import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/puzzle_sets.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/puzzles.dart';
import '../support/woodpecker.dart';

void main() {
  late Database database;
  late ProviderContainer container;
  late DateTime now;
  final four = [for (final id in 'abcd'.split('')) shortPuzzle(id)];

  setUp(() {
    now = DateTime(2026, 12, 31, 12);
    database = openTemporaryDatabase();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        clockProvider.overrideWithValue(() => now),
      ],
    );
  });
  tearDown(() {
    container.dispose();
    database.close();
  });

  Woodpecker woodpecker() => container.read(woodpeckerProvider.notifier);
  WoodpeckerSet only() => container.read(woodpeckerProvider).single;
  SetHistory history() => container.read(setHistoryProvider(only().id));

  WoodpeckerSet setWith(List<List<Went>> cycles, {WoodpeckerPlan plan = usualPlan, String? id}) {
    addSet(database, four, cycles: cycles, plan: plan, now: now, id: id);
    container.invalidate(woodpeckerProvider);
    return only();
  }

  Future<String?> create(
    List<Puzzle> puzzles, {
    int count = 25,
    Set<PuzzleTheme> themes = const {},
  }) => woodpecker().create(
    name: 'Set',
    source: PuzzlesInMemory(() async => puzzles),
    choice: PuzzleChoice(themes: themes, lowest: 1000, highest: 2000),
    count: count,
    plan: usualPlan,
    random: Random(1),
  );

  List<String> names(Iterable<Puzzle> puzzles) => [for (final puzzle in puzzles) puzzle.id];

  group('a new set', () {
    test('has the easiest puzzles at the front, and only what was asked for', () async {
      await create([
        shortPuzzle('hard', rating: 1900),
        shortPuzzle('easy', rating: 1100),
        shortPuzzle('too easy', rating: 900),
        longPuzzle('middle', rating: 1500),
      ]);
      expect(names(history().puzzles), ['easy', 'middle', 'hard']);
      expect((only().lowest, only().highest, only().size), (1100, 1900, 3));
      expect(only().stageOn(now), SetStage.fresh);
      expect(only().currentNumber, 1);
      expect(only().themes, isEmpty);
    });

    test('knows its themes', () async {
      final puzzles = [shortPuzzle('a'), longPuzzle('b')];
      await create(puzzles, themes: {PuzzleTheme.mateIn2});
      expect(only().themes, {PuzzleTheme.mateIn2});
      expect(names(history().puzzles), ['b']);
      final id = (await create(puzzles, themes: {PuzzleTheme.mateIn2, PuzzleTheme.mateIn1}))!;
      final set = container.read(woodpeckerSetProvider(id))!;
      expect(set.themes, {PuzzleTheme.mateIn1, PuzzleTheme.mateIn2});
      expect(set.size, 2);
    });

    test('is not made if there is nothing', () async {
      expect(await create([shortPuzzle('a', rating: 500)]), isNull);
      expect(container.read(woodpeckerProvider), isEmpty);
    });

    test('takes puzzles that are in no other set, as long as there are any', () async {
      final all = [for (var i = 0; i < 10; i++) shortPuzzle('$i')];
      final first = (await create(all, count: 6))!;
      final second = (await create(all, count: 6))!;
      Set<String> of(String id) => names(container.read(setHistoryProvider(id)).puzzles).toSet();
      expect(of(first), hasLength(6));
      expect(of(second), hasLength(6));
      expect(of(second), containsAll(names(all).toSet().difference(of(first))));
    });
  });

  test('goes from cycle to cycle', () async {
    await create(four, count: 4);
    final id = only().id;
    void finish(int cycle, String name, {bool isSolved = true, int seconds = 10}) =>
        woodpecker().finish(
          id,
          four.firstWhere((it) => it.id == name),
          cycle: cycle,
          isSolved: isSolved,
          time: Duration(seconds: seconds),
          startedAt: now,
        );
    DateTime today() => container.read(trainingProvider).today;

    finish(1, 'a');
    expect(only().stageOn(today()), SetStage.open);
    expect(only().open!.done, 1);
    expect(container.read(trainingProvider).doneToday, 1);
    expect(container.read(trainingProvider).daysInARow, 1);
    for (final name in ['b', 'c']) {
      finish(1, name);
    }
    // Somebody fell asleep over it.
    finish(1, 'd', isSolved: false, seconds: 3600);
    final first = only().finished.single;
    expect((first.solved, first.missed, first.accuracy), (3, 1, 0.75));
    expect(first.time, longestTime + const Duration(seconds: 30));
    expect(only().stageOn(today()), SetStage.resting);
    expect(only().currentNumber, 2);

    now = DateTime(2027, 1, 1, 0, 5);
    container.read(trainingProvider.notifier).refresh();
    expect(only().stageOn(today()), SetStage.ready);
    for (final name in ['a', 'b', 'c', 'd']) {
      finish(2, name, seconds: 5);
    }
    final second = only().finished.last;
    expect(second.average, const Duration(seconds: 5));
    expect(second.goalOf(only().plan), first.average * 0.5);
    expect(first.goalOf(only().plan), isNull);
    expect(container.read(trainingProvider).daysInARow, 2);
  });

  test('is through after the cycles of its plan, and can go on all the same', () {
    const plan = (cycles: 2, goal: null, breakDays: 1, order: CycleOrder.same);
    final set = setWith([
      [1, 1, 1, 1],
      [1, 1, 1, 1],
    ], plan: plan);
    expect(set.stageOn(now), SetStage.through);
    expect(set.currentNumber, 3);
    expect(set.finished.last.goalOf(plan), isNull);

    // Whoever wants more cycles later goes on where the plan was at its end.
    woodpecker().change(set.id, name: 'Longer', plan: usualPlan);
    expect(only().name, 'Longer');
    expect(only().stageOn(DateTime(2026, 12, 31)), SetStage.resting);
  });

  test('without a break, the next cycle can begin at once', () {
    final set = setWith(
      [
        [1, 1, 1, 1],
      ],
      plan: (cycles: 7, goal: 50, breakDays: 0, order: CycleOrder.same),
    );
    expect(set.stageOn(DateTime(2026, 12, 31)), SetStage.ready);
  });

  test('a cycle can end early, and counts with what was done', () {
    final set = setWith([
      [4, 8, null, null],
    ]);
    woodpecker().endCycle(set);
    expect(only().open, isNull);
    expect(only().finished.single.average, const Duration(seconds: 6));
    expect(only().currentNumber, 2);
    // There is none to end now.
    woodpecker().endCycle(only());
    expect(only().finished, hasLength(1));
  });

  test('goes away, and comes back', () {
    final set = setWith([
      [4, 8, null, null],
    ]);
    final restore = woodpecker().delete(set.id);
    expect(container.read(woodpeckerProvider), isEmpty);
    expect(container.read(woodpeckerSetProvider(set.id)), isNull);
    restore();
    expect(only().open!.done, 2);
    expect(history().puzzles, hasLength(4));
  });

  group('the order of what is left', () {
    List<String> left(CycleOrder order, int number, {String id = 'abcdef00'}) =>
        names(history().left(number, order: order, id: id));

    test('is the same in every cycle', () {
      setWith([
        [1, 1, 1, 1],
        [null, 1, null, null],
      ]);
      expect(left(CycleOrder.same, 2), ['a', 'c', 'd']);
      expect(left(CycleOrder.same, 3), ['a', 'b', 'c', 'd']);
    });

    test('is another one in every cycle, but stays when the app is opened again', () {
      setWith([
        [1, 1, 1, 1],
        [null, 1, null, null],
      ]);
      final orders = {
        for (var number = 3; number < 20; number++) left(CycleOrder.shuffled, number).join(),
      };
      expect(orders.length, greaterThan(5));
      expect(left(CycleOrder.shuffled, 3), left(CycleOrder.shuffled, 3));
      expect(left(CycleOrder.shuffled, 2), hasLength(3));
      expect(left(CycleOrder.shuffled, 2), isNot(contains('b')));
    });

    test('begins with what was missed, and then what took long', () {
      setWith([
        [3, 9, -2, -5],
      ]);
      expect(left(CycleOrder.hardestFirst, 2), ['d', 'c', 'b', 'a']);
    });
  });

  test('knows how it went before, and how long the rest took', () {
    setWith([
      [3, 9, -2, null],
      [2, null, null, null],
    ]);
    expect(history().before(2, four[1])!.time, const Duration(seconds: 9));
    expect(history().before(1, four[1]), isNull);
    expect(history().before(2, four[3]), isNull);
    expect(history().timeBefore(2, [four[1], four[2]]), const Duration(seconds: 11));
    expect(history().timeBefore(2, [four[1], four[3]]), isNull);
  });

  test('compares two cycles by the puzzles that were done in both', () {
    setWith([
      [3, 9, -2, null],
      [-2, null, 4, 7],
    ]);
    expect(history().compare(2, before: 1), (
      count: 2,
      solved: 1,
      time: const Duration(seconds: 6),
      solvedBefore: 1,
      timeBefore: const Duration(seconds: 5),
    ));
    expect(history().compare(1, before: 0), isNull);
  });

  test('finds the puzzles that do not get better', () {
    setWith([
      // Missed again and again, once missed, as slow as ever, better.
      [-9, 9, 8, 30],
      [-9, -3, 9, 3],
    ]);
    final stubborn = history().stubborn(average: only().finished.last.average);
    expect(names(stubborn.map((it) => it.puzzle)), ['a', 'b', 'c']);
    // Slow is only what takes longer than the others.
    expect(history().stubborn(average: const Duration(seconds: 10)), hasLength(2));
  });

  test('knows which themes go badly', () async {
    final puzzles = [shortPuzzle('a'), shortPuzzle('b'), longPuzzle('c')];
    addSet(
      database,
      puzzles,
      cycles: [
        [1, 1, -1],
      ],
      now: now,
    );
    container.invalidate(woodpeckerProvider);
    final themes = history().byTheme(1);
    expect(themes.first, (theme: PuzzleTheme.mateIn2, solved: 0, count: 1));
    expect(themes.last, (theme: PuzzleTheme.mateIn1, solved: 2, count: 2));
    expect(history().byTheme(2), isEmpty);
  });
}
