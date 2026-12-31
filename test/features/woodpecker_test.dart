import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/column_chart.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/exercises/puzzle_collections.dart';
import 'package:rooklab/features/training/training_screen.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations_en.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/puzzle_file.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

import '../support/app.dart';
import '../support/downloads.dart';
import '../support/exercises.dart';
import '../support/puzzles.dart';
import '../support/woodpecker.dart';

/// The time on the device. It only passes when a test says so.
late DateTime _now;

final _three = [
  shortPuzzle('a', rating: 900),
  shortPuzzle('b', rating: 1000),
  shortPuzzle('c', rating: 1100),
];

extension on WidgetTester {
  Future<void> startWith({
    List<Puzzle> puzzles = const [],
    Size screen = Screens.phone,
    FakeDownloads? downloads,
  }) => startApp(
    screen: screen,
    onBoard: false,
    downloads: downloads,
    overrides: [
      clockProvider.overrideWithValue(() => _now),
      puzzlesProvider.overrideWith((ref) async => puzzles),
    ],
  );

  List<WoodpeckerSet> get sets => container().read(woodpeckerProvider);

  /// Adds a set, and opens it.
  Future<String> openSet(
    List<List<Went>> cycles, {
    List<Puzzle>? puzzles,
    String name = 'Forks',
    Set<PuzzleTheme> themes = const {PuzzleTheme.fork},
    WoodpeckerPlan plan = usualPlan,
    bool isTraining = false,
  }) async {
    final id = addSet(
      container().read(databaseProvider),
      puzzles ?? _three,
      name: name,
      cycles: cycles,
      themes: themes,
      plan: plan,
      now: _now,
    );
    container().invalidate(woodpeckerProvider);
    await openAt('/training/woodpecker/$id${isTraining ? '/train' : ''}');
    if (isTraining) await letOtherSideMove();
    return id;
  }

  /// Lets the user think for so many [seconds].
  Future<void> think(int seconds) => pump(Duration(seconds: seconds));

  /// Lets the app go on by itself, and the other side make its first move.
  Future<void> goOn() async {
    await pump(const Duration(seconds: 1));
    await letOtherSideMove();
  }

  Future<void> send(List<AppLifecycleState> states) async {
    states.forEach(binding.handleAppLifecycleStateChanged);
    await pump();
  }

  /// Solves a short puzzle, without waiting for the next one.
  Future<void> solveNow() async {
    await tapMoves(['d1d8']);
    await pump(const Duration(milliseconds: 100));
  }

  Finder button(String text) => find.widgetWithText(FilledButton, text);

  bool isEnabled(Finder button) => widget<FilledButton>(button).enabled;
}

void main() {
  setUp(() => _now = DateTime(2026, 12, 31, 12));

  test('says times as exactly as somebody wants to know them', () {
    final l10n = AppLocalizationsEn();
    expect(
      [
        for (final seconds in [0.0, 6.44, 9.94, 9.96, 14.6, 59.6, 72, 599.4, 601, 3570, 4320])
          Duration(milliseconds: (seconds * 1000).round()).inWords(l10n),
      ],
      [
        ...['0.0 s', '6.4 s', '9.9 s', '9.9 s', '14 s', '59 s', '1 min 12 s', '9 min 59 s'],
        ...['10 min', '1 h 0 min', '1 h 12 min'],
      ],
    );
  });

  testWidgets('from no set to the end of its first cycle', (tester) async {
    await tester.startWith(puzzles: _three);
    await tester.openAt('/training');
    await tester.tapAndSettle(find.text('Puzzle sets'));
    expect(find.text('You have no sets of puzzles yet.'), findsOneWidget);
    await tester.tapAndSettle(tester.button('Create a set'));

    await tester.tapAndSettle(find.text('See them at once'));
    // Nobody has a rating yet, so all three fit.
    expect(find.text('Only 3 puzzles fit, so the set gets no more.'), findsOneWidget);
    await tester.tapAndSettle(tester.button('Create and start'));
    expect(tester.sets.single.name, 'Mixed puzzles');
    // That leads straight into it.
    await tester.letOtherSideMove();
    expect(find.text('1 of 3 · Cycle 1'), findsOneWidget);
    expect(find.text('counts as missed'), findsOneWidget);
    await tester.think(4);
    await tester.solve();
    // The next one comes by itself.
    await tester.goOn();
    expect(find.text('2 of 3 · Cycle 1'), findsOneWidget);
    await tester.solve();
    await tester.goOn();
    await tester.solve();
    await tester.goOn();

    expect(find.text('Cycle 1 is done'), findsOneWidget);
    expect(find.textContaining('Let it rest until tomorrow.'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Start cycle 2 now'), findsOneWidget);
    expect(find.textContaining('100% · '), findsOneWidget);
    expect(find.text('Mixed · 3 puzzles · rated 900 to 1100'), findsOneWidget);
    expect(find.textContaining('After the second cycle'), findsOneWidget);
    expect(tester.sets.single.finished.single.solved, 3);
    expect(tester.container().read(trainingProvider).doneToday, 3);

    await tester.openAt('/training');
    expect(find.text('Mixed puzzles: Cycle 2 begins tomorrow'), findsOneWidget);
    // It is a day of training like any other.
    await tester.openAt('/training/progress');
    expect(find.textContaining('No exercise'), findsNothing);
  });

  group('a new set', () {
    testWidgets('is about a theme, and as hard and as big as the user wants', (tester) async {
      await tester.startWith(
        puzzles: [
          for (var i = 0; i < 40; i++) shortPuzzle('$i', rating: 500 + i),
          for (var i = 0; i < 30; i++) longPuzzle('long$i', rating: 2900 + i),
        ],
      );
      await tester.openAt('/training/sets/new?method=woodpecker');
      expect(find.text('No puzzle fits. Choose something else.'), findsOneWidget);
      expect(tester.isEnabled(tester.button('Create and start')), isFalse);

      await tester.tapLine('How hard');
      Future<void> choose(double lowest, double highest) async {
        tester.widget<RangeSlider>(find.byType(RangeSlider)).onChanged!(
          RangeValues(lowest, highest),
        );
        await tester.pumpAndSettle();
      }

      // As far as it goes on both sides, which means everything.
      await choose(400, 2800);
      expect(find.text('Easy to very hard'), findsOneWidget);
      expect(find.text('Only 70 puzzles fit, so the set gets no more.'), findsOneWidget);

      await tester.tapLine('About');
      // One line is open at a time.
      expect(find.byType(RangeSlider), findsNothing);
      await tester.tapAndSettle(find.text('Mate in 2'));
      expect(find.text('Only 30 puzzles fit, so the set gets no more.'), findsOneWidget);
      await tester.tapLine('How many');
      await tester.tapAndSettle(find.text('25'));
      expect(find.text('25 puzzles'), findsOneWidget);
      expect(find.text('30 puzzles fit'), findsOneWidget);

      await tester.tapLine('How hard');
      await choose(700, 700);
      expect(find.text('600 to 700'), findsOneWidget);
      await choose(400, 700);
      expect(find.text('Up to 700'), findsOneWidget);
      await choose(2000, 2800);
      expect(find.text('From 2000'), findsOneWidget);
      await tester.tapLine('How hard');
      expect(find.byType(RangeSlider), findsNothing);

      await tester.tapAndSettle(tester.button('Create and start'));
      await tester.letOtherSideMove();
      final set = tester.sets.single;
      expect((set.name, set.size), ('Mate in 2', 25));
      expect(set.themes, {PuzzleTheme.mateIn2});
      expect(set.plan, usualPlan);

      // The next one has another name.
      await tester.openAt('/training/sets/new?method=woodpecker');
      await tester.tapLine('How hard');
      await choose(400, 2800);
      await tester.tapLine('About');
      await tester.tapAndSettle(find.text('Mate in 2'));
      await tester.tapAndSettle(tester.button('Create and start'));
      await tester.letOtherSideMove();
      expect(tester.sets.last.name, 'Mate in 2 2');
    });

    testWidgets('is about several themes', (tester) async {
      await tester.startWith(
        puzzles: [
          for (var i = 0; i < 3; i++) shortPuzzle('s$i'),
          for (var i = 0; i < 2; i++) longPuzzle('l$i'),
        ],
      );
      await tester.openAt('/training/sets/new?method=woodpecker');
      await tester.tapLine('About');
      for (final (theme, count) in [('Mate in 1', 3), ('Mate in 2', 5), ('Fork', 5)]) {
        await tester.tapAndSettle(find.widgetWithText(FilterChip, theme));
        expect(find.text('Only $count puzzles fit, so the set gets no more.'), findsOneWidget);
      }
      // Tapped again, a theme is no longer chosen.
      await tester.tapAndSettle(find.widgetWithText(FilterChip, 'Mate in 1'));
      expect(find.text('Only 2 puzzles fit, so the set gets no more.'), findsOneWidget);
      await tester.tapAndSettle(find.widgetWithText(FilterChip, 'Mate in 1'));

      await tester.tapAndSettle(tester.button('Create and start'));
      await tester.letOtherSideMove();
      final set = tester.sets.single;
      expect(set.themes, {PuzzleTheme.mateIn1, PuzzleTheme.mateIn2, PuzzleTheme.fork});
      expect((set.name, set.size), ('Mate in 1, Mate in 2 and 1 more', 5));
      // There is room for all of them here, but not in the name.
      await tester.openAt('/training/woodpecker/${set.id}');
      expect(find.textContaining('Mate in 1, Mate in 2, Fork · 5 puzzles'), findsOneWidget);
    });

    testWidgets('is mixed again when that is chosen', (tester) async {
      await tester.startWith(puzzles: [..._three, longPuzzle('l')]);
      await tester.openAt('/training/sets/new?method=woodpecker');
      await tester.tapLine('About');
      await tester.tapAndSettle(find.widgetWithText(FilterChip, 'Mate in 1'));
      expect(find.text('Only 3 puzzles fit, so the set gets no more.'), findsOneWidget);
      await tester.tapAndSettle(find.widgetWithText(FilterChip, 'Mixed'));
      expect(tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'Mixed')).selected, isTrue);
      await tester.tapAndSettle(tester.button('Create and start'));
      await tester.letOtherSideMove();
      expect(tester.sets.single.themes, isEmpty);
    });

    testWidgets('has the name and the plan that the user wants', (tester) async {
      await tester.startWith(puzzles: _three);
      await tester.openAt('/training/sets/new?method=woodpecker');
      Future<void> slide(int index, int step) async {
        final slider = tester.widget<Slider>(find.byType(Slider, skipOffstage: false).at(index));
        slider.onChanged!(step.toDouble());
        slider.onChangeEnd!(step.toDouble());
        await tester.pumpAndSettle();
      }

      expect(find.text('7 times'), findsOneWidget);
      await tester.tapLine('How often');
      await slide(0, 0);
      expect(find.text('3 times'), findsOneWidget);
      await tester.tapLine('How often');

      await tester.tapLine('More: name, where they come from, the plan');
      await tester.enterText(find.byType(TextField), '  Every morning ');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Hardest first'));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Hardest first'));
      expect(find.textContaining('First what you missed in the last cycle'), findsOneWidget);
      await slide(0, 0);
      await slide(1, 3);
      expect(find.textContaining('Any time will do', skipOffstage: false), findsOneWidget);
      await tester.tapAndSettle(tester.button('Create and start'));
      await tester.letOtherSideMove();
      final set = tester.sets.single;
      expect(set.name, 'Every morning');
      expect(set.plan, (cycles: 3, goal: null, breakDays: 3, order: CycleOrder.hardestFirst));
    });

    testWidgets('can come from a collection that was downloaded', (tester) async {
      final asked = <PuzzleQuery>[];
      await tester.startApp(
        onBoard: false,
        downloads: FakeDownloads({Download.puzzles100k}),
        overrides: [
          puzzlesOfProvider.overrideWith(
            (ref, collection) => collection == null
                ? PuzzlesInMemory(() async => _three)
                : PuzzlesInFile(
                    collection.folder,
                    read: (query) async {
                      asked.add(query);
                      return [
                        for (final puzzle in _three)
                          if (!query.except.contains(puzzle.id)) puzzle.row,
                      ];
                    },
                    count: (query) async => 5000,
                    otherwise: PuzzlesInMemory(() async => _three),
                  ),
          ),
        ],
      );
      await tester.openAt('/training/sets/new?method=woodpecker');
      expect(find.text('Only 3 puzzles fit, so the set gets no more.'), findsOneWidget);
      await tester.tapLine('More: name, where they come from, the plan');
      tester
          .widget<PuzzleCollections>(find.byType(PuzzleCollections, skipOffstage: false))
          .onSelected(Download.puzzles100k);
      await tester.pumpAndSettle();
      expect(find.text('5000 puzzles fit'), findsOneWidget);
      await tester.tapAndSettle(tester.button('Create and start'));
      await tester.letOtherSideMove();
      expect(asked.first.path, Download.puzzles100k.folder);
      expect(tester.sets.single.size, 3);
      // The other exercises still use what they used before.
      expect(tester.container().read(usedCollectionProvider), isNull);
    });
  });

  group('the time', () {
    testWidgets('runs while the user thinks, and at no other time', (tester) async {
      await tester.startWith();
      final id = await tester.openSet([], puzzles: [longPuzzle('a')], isTraining: true);
      Duration taken() =>
          WoodpeckerTable(tester.container().read(databaseProvider)).readAttempts(id).single.time;

      await tester.think(5);
      await tester.send([AppLifecycleState.inactive]);
      await tester.think(60);
      await tester.send([AppLifecycleState.resumed]);
      await tester.tapMoves(['h2h3']);
      // This is the time that the other side takes.
      await tester.letOtherSideMove();
      await tester.think(3);
      expect(find.byIcon(Icons.timer_outlined), findsOneWidget);
      await tester.solveRest('d1d8');
      expect(taken(), greaterThan(const Duration(seconds: 8)));
      expect(taken(), lessThan(const Duration(seconds: 11)));
    });

    testWidgets('is compared with the last time', (tester) async {
      await tester.startWith();
      await tester.openSet([
        [30, 1, -5],
      ], isTraining: true);
      expect(find.text('Last time: 30 s'), findsOneWidget);
      await tester.solveNow();
      expect(find.textContaining('faster than last time'), findsOneWidget);
      await tester.goOn();
      expect(find.text('Last time: 1.0 s'), findsOneWidget);
      await tester.think(20);
      await tester.solveNow();
      expect(find.textContaining('slower than last time'), findsOneWidget);
      await tester.goOn();
      expect(find.text('Last time: missed after 5.0 s'), findsOneWidget);
      await tester.solveNow();
      // That would compare nothing.
      expect(find.textContaining('than last time'), findsNothing);
      expect(find.textContaining('It took you'), findsOneWidget);
      await tester.goOn();
    });

    testWidgets('is hidden from those who do not want to see it', (tester) async {
      await tester.startWith();
      await tester.container().read(woodpeckerClockProvider.notifier).select(false);
      await tester.openSet([
        [30, 1, 5],
      ], isTraining: true);
      expect(find.byIcon(Icons.timer_outlined), findsNothing);
      expect(find.textContaining('Last time'), findsNothing);
      await tester.solveNow();
      expect(find.textContaining('than last time'), findsNothing);
      await tester.goOn();
    });
  });

  testWidgets('a wrong move counts at once, and the cycle goes on after it', (tester) async {
    await tester.startWith();
    final id = await tester.openSet([], isTraining: true);
    await tester.tapMoves(['d1d7']);
    expect(tester.sets.single.open!.missed, 1);
    expect(find.text('It comes back in the next cycle.'), findsOneWidget);
    // It is missed already, whatever comes after it. It was not the hint.
    expect(find.text('counts as missed'), findsNothing);
    expect(find.text('Missed, because of the hint'), findsNothing);
    await tester.pressButton('Try again');
    await tester.solve();
    expect(find.text('That is how it goes.'), findsOneWidget);
    expect(find.text('It comes back in the next cycle.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('1 of 3 · Cycle 1'), findsOneWidget);
    expect(tester.sets.single.open!.done, 1);

    // Closed, and opened again.
    await tester.tapAndSettle(find.byTooltip('Stop training'));
    expect(find.text('1 of 3 done'), findsOneWidget);
    await tester.tapAndSettle(tester.button('Go on'));
    await tester.letOtherSideMove();
    expect(find.text('2 of 3 · Cycle 1'), findsOneWidget);

    await tester.pressButton('Hint');
    expect(tester.sets.single.open!.missed, 2);
    expect(find.text('Missed, because of the hint'), findsOneWidget);
    await tester.solve();
    expect(find.text('Found, with a hint.'), findsOneWidget);
    expect(find.text('Missed, because of the hint'), findsOneWidget);
    expect(find.text('It comes back in the next cycle.'), findsOneWidget);
    await tester.pressButton('Next puzzle');
    await tester.letOtherSideMove();
    await tester.pressButton('Hint');
    await tester.pressButton('Show the move');
    expect(find.text('3 missed'), findsOneWidget);
    await tester.pressButton('See the cycle');
    expect(find.text('Cycle 1 is done'), findsOneWidget);
    expect(tester.sets.single.finished.single.accuracy, 0);
    expect(tester.sets.single.id, id);
  });

  testWidgets('waits for the user if they want that', (tester) async {
    await tester.startWith();
    await tester.container().read(woodpeckerGoesOnProvider.notifier).select(false);
    await tester.openSet([], isTraining: true);
    await tester.solve();
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('1 of 3 · Cycle 1'), findsOneWidget);
    await tester.tapAndSettle(find.text('Next puzzle'));
    expect(find.text('2 of 3 · Cycle 1'), findsOneWidget);
    await tester.letOtherSideMove();
  });

  testWidgets('the times below the columns fit side by side on a phone', (tester) async {
    for (final screen in [Screens.smallPhone, Screens.phone]) {
      await tester.startWith(screen: screen);
      await tester.openSet([
        for (final seconds in [140, 130, 119, 95, 61, 59]) [seconds, seconds, seconds],
      ]);
      await tester.ensureVisible(find.byType(ColumnChart).first);
      await tester.pumpAndSettle();
      Rect? before;
      for (final time in ['2:20', '2:10', '1:59', '1:35', '1:01', '59 s']) {
        final text = find.descendant(of: find.byType(ColumnChart).first, matching: find.text(time));
        expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse);
        final rect = tester.getRect(text);
        if (before != null) expect(rect.left, greaterThan(before.right + 4));
        before = rect;
      }
      // Nobody who listens has to find out what 2:20 means.
      expect(find.bySemanticsLabel(RegExp('^Cycle 1: 2 min 20 s')), findsOneWidget);
    }
  });

  testWidgets('shows whether it works', (tester) async {
    await tester.startWith(screen: Screens.desktop);
    await tester.openSet(
      [
        [20, -40, 60],
        [10, 12, 14],
        [5, -9, 70],
      ],
      plan: (cycles: 3, goal: 50, breakDays: 1, order: CycleOrder.same),
    );
    expect(find.text('All 3 cycles are done'), findsOneWidget);
    expect(find.text('A puzzle took 40 s in cycle 1, and 28 s in cycle 3.'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'One more cycle'), findsOneWidget);

    expect(find.byType(ColumnChart), findsOneWidget);
    expect(find.bySemanticsLabel('Cycle 2: 12 s, and the goal was 20 s'), findsOneWidget);
    expect(find.text('67%'), findsWidgets);
    await tester.tapLine('Cycle 3');
    expect(find.text('33 points less than in cycle 2'), findsOneWidget);
    expect(find.text('133% more than in cycle 2'), findsOneWidget);
    expect(find.text('2 min 0 s in cycle 1'), findsOneWidget);
    expect(find.textContaining('done in both cycles'), findsNothing);
    await tester.tapLine('Solved at once, by cycle');
    expect(find.bySemanticsLabel('Cycle 1: 2 solved, 1 missed'), findsOneWidget);
    await tester.tapLine('All cycles');
    expect(find.textContaining('2 solved, 1 missed'), findsNWidgets(2));

    // One was missed, one is slower than ever, and one is better.
    expect(find.text('2 puzzles are not getting better yet'), findsOneWidget);
    await tester.tapLine('Show which ones');
    expect(find.textContaining('Missed twice in 3 cycles'), findsOneWidget);
    expect(find.textContaining('1 min 10 s, and 1 min 0 s the first time'), findsOneWidget);
    await tester.tapAndSettle(find.textContaining('Missed twice in 3 cycles'));
    await tester.letOtherSideMove();
    expect(find.text('Puzzle 1 of 2'), findsOneWidget);
    await tester.solve();
    await tester.tapAndSettle(find.text('Next puzzle'));
    await tester.letOtherSideMove();
    await tester.solve();
    await tester.tapAndSettle(find.text('Back to the set'));
    expect(find.byType(ExerciseView), findsNothing);
    // The button leads to all of them.
    await tester.tapAndSettle(tester.button('Look'));
    expect(find.text('Puzzle 1 of 2'), findsOneWidget);
    await tester.letOtherSideMove();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    // This was only to look at them.
    expect(tester.sets.single.cycles, hasLength(3));
    expect(tester.sets.single.open, isNull);
  });

  testWidgets('says how a mixed set went with each theme, and lists what is left', (tester) async {
    await tester.startWith(screen: Screens.desktop);
    final many = [
      for (var i = 0; i < 8; i++) shortPuzzle('s$i'),
      for (var i = 0; i < 4; i++) longPuzzle('l$i'),
    ];
    await tester.openSet(
      [
        [for (var i = 0; i < 8; i++) -3, for (var i = 0; i < 4; i++) 3],
        [1, 1, for (var i = 2; i < 12; i++) null],
      ],
      puzzles: many,
      themes: {},
    );
    expect(find.text('Cycle 2 of 7'), findsOneWidget);
    expect(find.text('2 of 12 done'), findsOneWidget);
    expect(find.text('The other 10 took 30 s in cycle 1.'), findsOneWidget);
    expect(find.textContaining('After the second cycle'), findsOneWidget);
    await tester.tapLine('Cycle 2');
    // Those two were missed the first time.
    expect(find.text('100 points more than in cycle 1'), findsOneWidget);
    expect(find.text('67% less than in cycle 1'), findsOneWidget);
    expect(find.text('Compared by the 2 puzzles that were done in both cycles'), findsOneWidget);
    expect(find.text('Weakest: Mate in 1'), findsOneWidget);
    await tester.tapLine('By theme, in cycle 1');
    expect(find.text('0 of 8'), findsOneWidget);
    expect(find.text('4 of 4'), findsOneWidget);
    // Six were missed the last time, five of them can be seen.
    await tester.tapLine('Show which ones');
    expect(find.textContaining('Missed once in 1 cycle'), findsNWidgets(5));
    await tester.tapAndSettle(find.text('Show all 6'));
    expect(find.textContaining('Missed once in 1 cycle'), findsNWidgets(6));
    // Back closes the puzzle, not the set.
    await tester.tapAndSettle(find.textContaining('Missed once in 1 cycle').first);
    expect(find.byType(ExerciseView), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Cycle 2 of 7'), findsOneWidget);
  });

  testWidgets('has a goal for the next cycle', (tester) async {
    await tester.startWith();
    final id = await tester.openSet(
      [
        [10, 20, 30],
      ],
      plan: (cycles: 7, goal: 50, breakDays: 0, order: CycleOrder.same),
    );
    expect(find.text('Your goal: 10 s for a puzzle. In cycle 1 it was 20 s.'), findsOneWidget);
    tester
        .container()
        .read(woodpeckerProvider.notifier)
        .change(
          id,
          name: 'Forks',
          plan: (cycles: 7, goal: null, breakDays: 0, order: CycleOrder.same),
        );
    await tester.pumpAndSettle();
    expect(find.textContaining('In cycle 1 a puzzle took 20 s.'), findsOneWidget);
    // Nothing was missed and nothing is slow, so there is nothing to look at.
    expect(find.textContaining('not getting better yet'), findsNothing);
    expect(find.text('Look'), findsNothing);
  });

  testWidgets('its name, its plan and what holds for all sets can change', (tester) async {
    await tester.startWith();
    await tester.openSet([]);
    await tester.chooseFromMenu('Options');
    await tester.enterText(find.byType(TextField), 'Knights');
    tester.widget<Slider>(find.byType(Slider).first).onChangeEnd!(2);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.textContaining('Show the clock'));
    await tester.tapAndSettle(find.textContaining('Show the clock'));
    await tester.tapAndSettle(find.byTooltip('Back to the set'));
    expect(find.text('Knights'), findsOneWidget);
    expect(find.text('Cycle 1 of 5'), findsOneWidget);
    expect(tester.container().read(woodpeckerClockProvider), isFalse);

    // Without a name, it keeps its own.
    await tester.chooseFromMenu('Options');
    await tester.enterText(find.byType(TextField), ' ');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Knights'), findsOneWidget);
  });

  testWidgets('a cycle can end early', (tester) async {
    await tester.startWith();
    await tester.openSet([
      [3, 4, null],
    ]);
    Future<void> choose(String answer) async {
      await tester.tapAndSettle(find.byTooltip('More'));
      await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'End this cycle'));
      expect(find.textContaining('1 puzzle of cycle 1 is not done yet.'), findsOneWidget);
      await tester.tapAndSettle(
        find.descendant(of: find.byType(OverflowBar), matching: find.text(answer)),
      );
    }

    await choose('Cancel');
    expect(tester.sets.single.open, isNotNull);
    await choose('End this cycle');
    expect(find.text('Cycle 1 is done'), findsOneWidget);
  });

  testWidgets('can be deleted, and brought back', (tester) async {
    await tester.startWith();
    final id = await tester.openSet([
      [3, 4, 5],
    ]);
    await tester.tapAndSettle(find.byTooltip('More'));
    await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'Delete the set'));
    expect(find.text('You have no sets of puzzles yet.'), findsOneWidget);
    await tester.tapAndSettle(find.text('Undo'));
    expect(find.text('Forks'), findsOneWidget);

    // An old address leads nowhere, and says so.
    tester.container().read(woodpeckerProvider.notifier).delete(id);
    for (final page in ['', '/train', '/options']) {
      await tester.openAt('/training/woodpecker/$id$page');
      expect(find.text('This set is no longer there.'), findsOneWidget);
    }
    await tester.tapAndSettle(find.byTooltip('Back to your sets'));
    expect(find.text('You have no sets of puzzles yet.'), findsOneWidget);
  });

  testWidgets('the overviews say what is waiting', (tester) async {
    await tester.startWith();
    Future<void> expectStatus(String status) async {
      await tester.openAt('/training');
      expect(
        find.descendant(of: find.byType(TrainingScreen), matching: find.text(status)),
        findsOneWidget,
      );
    }

    const short = (cycles: 1, goal: 50, breakDays: 1, order: CycleOrder.same);
    await tester.openSet(
      [
        [1, 1, 1],
      ],
      name: 'Done',
      plan: short,
    );
    await expectStatus('All cycles are done');
    await tester.openSet([
      [1, 1, 1],
    ], name: 'Tomorrow');
    await expectStatus('Tomorrow: Cycle 2 begins tomorrow');
    await tester.openSet([
      [1, null, null],
    ], name: 'Open');
    await expectStatus('Open: cycle 1, 1 of 3');
    await tester.openSet([], name: 'New');
    await expectStatus('2 sets are waiting');

    await tester.tapAndSettle(find.text('Puzzle sets'));
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('All 1 cycles are done'), findsNothing);
    expect(find.text('The cycle is done'), findsOneWidget);
    expect(find.text('Cycle 1: 1 of 3 done'), findsOneWidget);
    expect(find.text('Not begun'), findsOneWidget);
    await tester.tapAndSettle(find.text('Open'));
    expect(find.text('Cycle 1 of 7'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Back to your sets'));
    await tester.tapAndSettle(find.text('New set'));
    expect(find.text('What do you want?'), findsOneWidget);

    // Days later, all of them are.
    _now = DateTime(2027, 1, 5);
    tester.container().read(trainingProvider.notifier).refresh();
    await expectStatus('3 sets are waiting');
  });

  testWidgets('a new set that cannot be stored says so', (tester) async {
    await tester.startApp(
      onBoard: false,
      overrides: [puzzlesOfProvider.overrideWith((ref, collection) => _Broken())],
    );
    await tester.openAt('/training/sets/new?method=woodpecker');
    await tester.tapAndSettle(tester.button('Create and start'));
    expect(tester.takeException(), isStateError);
    expect(find.text('The puzzles could not be read.'), findsOneWidget);
    expect(tester.isEnabled(tester.button('Create and start')), isTrue);
  });
}

class _Broken implements PuzzleSource {
  @override
  Future<int> count({
    required int lowest,
    required int highest,
    Set<PuzzleTheme> themes = const {},
  }) async => 9;

  @override
  dynamic noSuchMethod(Invocation invocation) => Future<List<Puzzle>>.error(StateError('broken'));
}

extension on WidgetTester {
  Future<void> solveRest(String move) async {
    await tapMoves([move]);
    await letOtherSideMove();
  }
}
