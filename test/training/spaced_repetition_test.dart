import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/memory.dart';
import 'package:rooklab/training/puzzle_sets.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/spaced_statistics.dart';
import 'package:rooklab/training/training.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/puzzles.dart';
import '../support/spaced.dart';

void main() {
  late Database database;
  late ProviderContainer container;
  late DateTime now;
  final four = [
    for (final (index, id) in 'abcd'.split('').indexed) shortPuzzle(id, rating: 1000 + index),
  ];

  setUp(() {
    // A Thursday.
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

  SpacedRepetition spaced() => container.read(spacedProvider.notifier);
  SpacedSet only() => container.read(spacedProvider).single;
  DateTime today() => container.read(trainingProvider).today;

  SpacedSet setWith(
    Map<String, List<Happened>> log, {
    SpacedPlan plan = const SpacedPlan(),
    List<Puzzle>? puzzles,
  }) {
    addSpacedSet(database, puzzles ?? four, log: log, plan: plan, now: now, id: 'set');
    container.invalidate(spacedProvider);
    return only();
  }

  List<String> names(Iterable<SpacedPuzzle> puzzles) => [for (final it in puzzles) it.puzzle.id];

  group('a new set', () {
    Future<String?> create(List<Puzzle> puzzles, {int count = 25, Set<PuzzleTheme>? themes}) =>
        spaced().create(
          name: 'Set',
          source: PuzzlesInMemory(() async => puzzles),
          choice: PuzzleChoice(themes: themes ?? const {}, lowest: 1000, highest: 2000),
          count: count,
          plan: const SpacedPlan(atOnce: 30),
          random: Random(1),
        );

    test('has the easiest puzzles at the front, and only what was asked for', () async {
      final id = await create(
        [
          shortPuzzle('hard', rating: 1900),
          shortPuzzle('easy', rating: 1100),
          shortPuzzle('too easy', rating: 900),
          longPuzzle('middle', rating: 1500),
        ],
        themes: {PuzzleTheme.mateIn1, PuzzleTheme.mateIn2},
      );
      for (final _ in ['as it was made', 'as it was read']) {
        expect(only().id, id);
        expect(names(only().puzzles), ['easy', 'middle', 'hard']);
        expect((only().name, only().size), ('Set', 3));
        expect((only().lowest, only().highest), (1100, 1900));
        expect(only().themes, {PuzzleTheme.mateIn1, PuzzleTheme.mateIn2});
        expect(only().plan.atOnce, 30);
        container.invalidate(spacedProvider);
      }
    });

    test('is not made if there is nothing', () async {
      expect(await create([shortPuzzle('a', rating: 500)]), isNull);
      expect(container.read(spacedProvider), isEmpty);
    });

    test('takes puzzles that are in no other set, as long as there are any', () async {
      final all = [for (var i = 0; i < 10; i++) shortPuzzle('$i')];
      await create(all, count: 6);
      await create(all, count: 6);
      final [first, second] = container.read(spacedProvider);
      expect(second.size, 6);
      expect(
        names(second.puzzles).toSet(),
        containsAll({for (final it in all) it.id}.difference(names(first.puzzles).toSet())),
      );
    });
  });

  group('a puzzle', () {
    SpacedPuzzle after(List<Happened> log, {SpacedPlan plan = const SpacedPlan()}) {
      database.execute('DELETE FROM spaced_sets');
      database.execute('DELETE FROM spaced_puzzles');
      database.execute('DELETE FROM spaced_log');
      return setWith({'a': log}, plan: plan)['a']!;
    }

    test('is new until it was there', () {
      final puzzle = after([]);
      expect(puzzle.stage, SpacedStage.fresh);
      expect((puzzle.dueOn, puzzle.daysAway, puzzle.memory), (null, null, null));
      expect(puzzle.recallOn(today()), 0);
    });

    test('comes back after a break that fits how well it is known', () {
      expect(after([knew(0)]).daysAway, 5);
      expect(after([knew(0, seconds: 5)]).daysAway, 5);
      expect(after([(0, SpacedEvent.quick, seconds: 5)]).daysAway, 9);
      expect(after([(0, SpacedEvent.slow, seconds: 80)]).daysAway, 2);
      expect(after([missed(0)]).daysAway, 1);
      expect(after([knew(0)]).dueOn, DateTime(2027, 1, 5));
      expect(after([knew(5), knew(0)]).daysAway, inInclusiveRange(14, 16));
    });

    test('comes back tomorrow after a mistake, however well it was known', () {
      final log = [knew(140), knew(135), knew(121), knew(87), missed(12)];
      final puzzle = after(log);
      expect(puzzle.daysAway, 1);
      expect(puzzle.slips, 1);
      // And if it is known then, it does not begin at the start.
      expect(after([...log, knew(11)]).daysAway, greaterThan(21));
    });

    test('goes from stage to stage', () {
      expect(after([missed(0)]).stage, SpacedStage.learning);
      expect(after([knew(5), knew(0)]).stage, SpacedStage.learning);
      expect(after([knew(19), knew(14), knew(0)]).stage, SpacedStage.known);
      final log = [knew(140), knew(135), knew(121), knew(87), knew(12)];
      expect(after(log).stage, SpacedStage.mastered);
    });

    test('varies a little, but is the same each time', () {
      final log = [knew(140), knew(135), knew(121), knew(87), knew(12)];
      final set = setWith({for (final puzzle in four) puzzle.id: log});
      final days = [for (final puzzle in set.puzzles) puzzle.daysAway!];
      expect(days.toSet().length, greaterThan(1));
      expect(days, everyElement(inInclusiveRange(143, 159)));
      container.invalidate(spacedProvider);
      expect([for (final puzzle in only().puzzles) puzzle.daysAway], days);
    });

    test('stays away no longer than the user wants', () {
      final log = [knew(140), knew(135), knew(121), knew(87), knew(12)];
      final puzzle = after(log, plan: const SpacedPlan(longest: 30));
      expect(puzzle.daysAway, inInclusiveRange(28, 30));
      expect(puzzle.stage, SpacedStage.known);
    });

    test('does not come back on a day off', () {
      SpacedPuzzle withOff(List<int> daysOff, List<Happened> log) =>
          after(log, plan: SpacedPlan(daysOff: daysOff));
      // Without that, it is a Tuesday.
      expect(after([knew(0)]).dueOn!.weekday, DateTime.tuesday);
      expect(withOff([DateTime.tuesday], [knew(0)]).daysAway, 6);
      expect(withOff([DateTime.tuesday, DateTime.wednesday], [knew(0)]).daysAway, 4);
      // After a mistake there is only one way to go, because it cannot be the same day again.
      expect(withOff([DateTime.friday], [missed(0)]).daysAway, 2);
      final onlyThursday = [
        for (var day = 1; day <= 7; day++)
          if (day != DateTime.thursday) day,
      ];
      expect(withOff(onlyThursday, [missed(0)]).daysAway, 7);
      expect(withOff(onlyThursday, [knew(0)]).daysAway, 7);
      // Nobody can choose that, but it must not end the app.
      expect(withOff([1, 2, 3, 4, 5, 6, 7], [knew(0)]).daysAway, 5);
    });

    test('slips when it was known and is forgotten', () {
      const plan = SpacedPlan(slips: 3);
      // Missed again before it was known is not forgotten again.
      expect(after([missed(9), missed(8), knew(7), missed(6), missed(5)]).slips, 1);
      final log = [knew(9), missed(8), knew(7), missed(6), knew(5), missed(4)];
      expect(after(log).isSlipping, isFalse);
      expect(after(log, plan: plan).isSlipping, isTrue);
      expect(after(log, plan: plan).isLeftOut, isFalse);
      final leftOut = after(log, plan: plan.change(leavesOut: true));
      expect((leftOut.isLeftOut, leftOut.dueOn, leftOut.daysAway), (true, null, null));
    });

    test('can be left out, taken in, and begun again', () {
      const Happened out = (3, SpacedEvent.paused, seconds: 0);
      const Happened back = (2, SpacedEvent.resumed, seconds: 0);
      const Happened anew = (2, SpacedEvent.restarted, seconds: 0);
      final log = [knew(9), missed(8), knew(7), missed(6), out];
      expect(after(log).isLeftOut, isTrue);
      final resumed = after([...log, back]);
      expect((resumed.isLeftOut, resumed.slips), (false, 0));
      expect(resumed.dueOn, isNotNull);
      final restarted = after([...log, anew]);
      expect((restarted.isLeftOut, restarted.slips), (false, 0));
      expect((restarted.stage, restarted.answers), (SpacedStage.fresh, 0));
      // What was before still counts for the statistics.
      expect(restarted.reviews, hasLength(3));
      expect(after([...log, anew, knew(1)]).daysAway, 5);
    });
  });

  group('a training', () {
    test('has what is due first, and then new puzzles', () {
      final set = setWith({
        'c': [knew(6)],
        'd': [knew(9)],
      });
      expect(names(set.dueOn(today())), ['d', 'c']);
      expect(names(set.trainingOn(today())), ['d', 'c', 'a', 'b']);
      expect(names(set.trainingOn(today(), more: true)), ['a', 'b']);
      expect(set.nextAfter(today()), isNull);
    });

    test('has them in the order that the user wants', () {
      final log = {
        'b': [knew(6)],
        'c': [knew(9)],
        'd': [knew(7)],
      };
      final puzzles = [...four, for (final id in 'efg'.split('')) shortPuzzle(id, rating: 1500)];
      SpacedSet order(DueOrder order, [NewPlace place = NewPlace.last]) {
        database.execute('DELETE FROM spaced_sets');
        database.execute('DELETE FROM spaced_puzzles');
        return setWith(
          log,
          puzzles: puzzles,
          plan: SpacedPlan(order: order, newPlace: place),
        );
      }

      expect(names(order(DueOrder.weakestFirst).dueOn(today())), ['c', 'd', 'b']);
      expect(names(order(DueOrder.easiestFirst).dueOn(today())), ['b', 'c', 'd']);
      final shuffled = order(DueOrder.shuffled);
      expect(
        {for (var day = 0; day < 20; day++) names(shuffled.dueOn(dayAfter(today(), day))).join()}
            .length,
        greaterThan(3),
      );
      expect(names(shuffled.dueOn(today())), names(shuffled.dueOn(today())));

      List<String> training(NewPlace place) =>
          names(order(DueOrder.easiestFirst, place).trainingOn(today()));
      expect(training(NewPlace.first).join(), 'aefgbcd');
      expect(training(NewPlace.last).join(), 'bcdaefg');
      expect(training(NewPlace.between).join(), 'abecfdg');
    });

    test('has no more than the user wants in one go', () {
      final set = setWith({
        'c': [knew(6)],
        'd': [knew(9)],
      }, plan: const SpacedPlan(inOneGo: 3));
      expect(names(set.trainingOn(today())), ['d', 'c', 'a']);
      final small = SpacedPlan.parse('{"inOneGo": 1}');
      spaced().change('set', name: 'Few', plan: small);
      expect(names(only().trainingOn(today())), ['d']);
      expect(only().name, 'Few');
    });

    test('has no new puzzles while enough are being learned', () {
      final set = setWith({
        'a': [knew(1)],
        'b': [knew(1)],
      }, plan: const SpacedPlan(atOnce: 3));
      expect(names(set.ready), ['c']);
      spaced().change('set', name: 'Set', plan: const SpacedPlan(atOnce: 2));
      expect(only().ready, isEmpty);
      expect(only().trainingOn(today()), isEmpty);
      expect(only().nextAfter(today()), (day: DateTime(2027, 1, 4), count: 2));
      // Unless somebody wants more all the same.
      expect(names(only().trainingOn(today(), more: true)), ['c', 'd']);
      spaced().change('set', name: 'Set', plan: const SpacedPlan(atOnce: 1));
      expect(only().ready, isEmpty);
    });

    test('has as many new puzzles on a day as the page says that there are', () {
      final many = [for (var i = 0; i < 40; i++) shortPuzzle('p$i')];
      const plan = SpacedPlan(inOneGo: 20, atOnce: 200);
      final set = setWith({}, puzzles: many, plan: plan);
      expect(set.newOn(today()), hasLength(dailyWith(plan)));
      expect(dailyWith(plan), greaterThan(20));
      // They do not all fit into one training. The rest is for the next one.
      expect(set.trainingOn(today()), hasLength(20));
    });

    test('has as many new puzzles as belong to the day', () {
      final many = [for (var i = 0; i < 12; i++) shortPuzzle('p$i')];
      final log = {
        for (var i = 0; i < 3; i++) 'p$i': [missed(1)],
      };
      const plan = SpacedPlan(inOneGo: 5, atOnce: 10);
      final set = setWith(log, puzzles: many, plan: plan);
      expect(set.ready, hasLength(7));
      expect(names(set.newOn(today())), ['p3', 'p4']);
      expect(names(set.trainingOn(today())), ['p0', 'p1', 'p2', 'p3', 'p4']);

      // What was done today takes room as well, so there is an end.
      void did(int from, int to) {
        for (var i = from; i < to; i++) {
          spaced().finish('set', many[i], isSolved: false, time: const Duration(seconds: 9));
        }
      }

      did(0, 4);
      expect(only().puzzles.where((it) => it.wasDoneOn(today())), hasLength(4));
      expect(names(only().newOn(today())), ['p4']);
      did(4, 5);
      expect(only().newOn(today()), isEmpty);
      expect(only().trainingOn(today()), isEmpty);
      // Whoever wants more gets those that are ready.
      expect(only().trainingOn(today(), more: true), hasLength(5));
      // On the next day, all of them are due, and there is no room for others.
      now = DateTime(2027, 1, 1, 12);
      container.read(trainingProvider.notifier).refresh();
      expect(only().dueOn(today()), hasLength(5));
      expect(only().newOn(today()), isEmpty);
    });

    test('has nothing that was left out', () {
      final set = setWith({
        'a': [(1, SpacedEvent.paused, seconds: 0)],
        'b': [knew(9), (1, SpacedEvent.paused, seconds: 0)],
      });
      expect(names(set.trainingOn(today())), ['c', 'd']);
      expect(names(set.leftOut), ['a', 'b']);
      expect(set.stages, {
        SpacedStage.fresh: 2,
        SpacedStage.learning: 0,
        SpacedStage.known: 0,
        SpacedStage.mastered: 0,
      });
    });
  });

  test('remembers each answer, and counts it as training', () {
    setWith({});
    final after = spaced().finish(
      'set',
      four.first,
      isSolved: true,
      time: const Duration(seconds: 30),
    )!;
    expect(after.daysAway, 5);
    expect(only()['a']!.last!.event, SpacedEvent.solved);
    expect(container.read(trainingProvider).doneToday, 1);
    expect(container.read(trainingProvider).daysInARow, 1);
    // The rating of the user stays as it is.
    expect(container.read(trainingProvider).puzzles, isEmpty);

    // Somebody fell asleep over it.
    spaced().finish('set', four[1], isSolved: false, time: const Duration(hours: 1));
    expect(only()['b']!.last!.time, longestTime);
    expect(only()['b']!.daysAway, 1);
    expect(only().stages[SpacedStage.learning], 2);

    // What is in memory is what is stored.
    final before = [for (final it in only().puzzles) (it.log, it.dueOn, it.stage)];
    container.invalidate(spacedProvider);
    expect(
      [for (final it in only().puzzles) (it.log, it.dueOn, it.stage)].toString(),
      before.toString(),
    );
    expect(spaced().finish('gone', four.first, isSolved: true, time: Duration.zero), isNull);
  });

  test('what was done to a puzzle can be taken back', () {
    setWith({
      'a': [knew(1)],
    });
    final undo = spaced().note('set', four.first, SpacedEvent.restarted);
    expect(only()['a']!.stage, SpacedStage.fresh);
    undo();
    expect(only()['a']!.stage, SpacedStage.learning);
    expect(only()['a']!.log, hasLength(1));
    spaced().note('gone', four.first, SpacedEvent.paused)();
    expect(only()['a']!.isLeftOut, isFalse);
  });

  test('a deleted set can come back', () {
    setWith({
      'a': [knew(1)],
    });
    final restore = spaced().delete('set');
    expect(container.read(spacedProvider), isEmpty);
    expect(container.read(spacedSetProvider('set')), isNull);
    restore();
    expect(only().stages[SpacedStage.learning], 1);
  });

  test('what is due is due today, after everything else', () {
    setWith({
      'b': [knew(6)],
      'c': [knew(9)],
    });
    final due = container.read(dueProvider);
    expect([for (final it in due.cast<DuePuzzle>()) it.puzzle.puzzle.id], ['c', 'b']);
    // It is the same, whatever has happened to it since.
    spaced().finish('set', four[1], isSolved: false, time: Duration.zero);
    final set = only();
    expect(DuePuzzle(set, set['b']!), due.last);
    expect(DuePuzzle(set, set['c']!), isNot(due.last));
    expect(container.read(dueProvider), hasLength(1));
  });

  group('the statistics', () {
    SpacedStatistics of(SpacedSet set) => SpacedStatistics(set, today: today());

    test('say what comes back on the next days', () {
      final statistics = of(
        setWith({
          'a': [knew(20)],
          'b': [knew(5)],
          'c': [knew(0)],
          'd': [missed(0)],
        }),
      );
      expect([for (final it in statistics.weekAhead) it.count], [2, 1, 0, 0, 0, 1, 0]);
      expect(statistics.weekAhead.last.day, DateTime(2027, 1, 6));
    });

    test('say how much is still known when it comes back', () {
      final statistics = of(
        setWith({
          // The first answer says nothing about that.
          'a': [knew(80), knew(60), missed(20), knew(19)],
          'b': [missed(10), knew(9), knew(4)],
        }),
      );
      expect(statistics.recent, (known: 3, count: 4));
      expect(
        [for (final it in statistics.byBreak) (it.range.from, it.recall)],
        [
          (0, (known: 2, count: 2)),
          (2, (known: 1, count: 1)),
          (8, (known: 1, count: 1)),
          (22, (known: 0, count: 1)),
        ],
      );
      expect(statistics.byDay[DateTime(2026, 12, 31 - 10)], 1);
      expect(statistics.byDay, hasLength(7));
    });

    test('name the weak themes and the puzzles that keep slipping', () {
      final slips = [knew(9), missed(8), knew(7), missed(6)];
      final set = setWith(
        {
          'a': slips,
          'b': [...slips, knew(5), missed(4)],
          'c': [knew(9)],
          'long': [knew(9), knew(3), knew(1)],
        },
        puzzles: [...four, longPuzzle('long', rating: 1500)],
        plan: const SpacedPlan(slips: 2),
      );
      expect(names(of(set).slipping), ['b', 'a']);
      expect(of(set).byTheme, [
        (theme: PuzzleTheme.mateIn1, solved: 6, count: 11),
        (theme: PuzzleTheme.mateIn2, solved: 3, count: 3),
      ]);
    });

    test('are empty at the start', () {
      final statistics = of(setWith({}));
      expect(statistics.recent, (known: 0, count: 0));
      expect(statistics.byBreak, isEmpty);
      expect(statistics.byDay, isEmpty);
      expect(statistics.byTheme, isEmpty);
      expect(statistics.slipping, isEmpty);
    });
  });
}
