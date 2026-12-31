import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/column_chart.dart';
import 'package:rooklab/design/day_grid.dart';
import 'package:rooklab/features/training/reviewed_puzzles.dart';
import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/l10n/app_localizations_en.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';

import '../support/app.dart';
import '../support/exercises.dart';
import '../support/puzzles.dart';
import '../support/spaced.dart';

/// The time on the device. It only passes when a test says so.
late DateTime _now;

final _three = [
  shortPuzzle('a', rating: 900),
  shortPuzzle('b', rating: 1000),
  shortPuzzle('c', rating: 1100),
];

extension on WidgetTester {
  Future<void> startWith({List<Puzzle> puzzles = const [], Size screen = Screens.phone}) =>
      startApp(
        screen: screen,
        onBoard: false,
        overrides: [
          clockProvider.overrideWithValue(() => _now),
          puzzlesProvider.overrideWith((ref) async => puzzles),
        ],
      );

  SpacedSet get set => container().read(spacedProvider).single;

  /// Adds a set with the identifier `set`, and opens its page, or one [below] it.
  Future<void> openSet(
    Map<String, List<Happened>> log, {
    List<Puzzle>? puzzles,
    Set<PuzzleTheme> themes = const {PuzzleTheme.fork},
    SpacedPlan plan = const SpacedPlan(),
    String below = '',
  }) async {
    addSpacedSet(
      container().read(databaseProvider),
      puzzles ?? _three,
      log: log,
      themes: themes,
      plan: plan,
      now: _now,
      id: 'set',
    );
    container().invalidate(spacedProvider);
    await openAt('/training/spaced/set$below');
    if (below != '') await letOtherSideMove();
  }

  Future<void> scrollTo(Finder finder) async {
    await scrollUntilVisible(finder, 150, scrollable: find.byType(Scrollable).last);
    await pumpAndSettle();
  }

  Future<void> tapButton(String text) async {
    await tapAndSettle(find.text(text));
    await letOtherSideMove();
  }

  Finder button(String text) => find.widgetWithText(FilledButton, text);
}

void main() {
  // A Thursday.
  setUp(() => _now = DateTime(2026, 12, 31, 12));

  testWidgets('starts with an explanation, and leads to the first set', (tester) async {
    await tester.startWith(
      puzzles: [
        for (var i = 0; i < 20; i++) shortPuzzle('s$i'),
        for (var i = 0; i < 20; i++) longPuzzle('l$i'),
      ],
    );
    await tester.openAt('/training');
    await tester.scrollTo(find.text('Puzzle sets'));
    await tester.tapAndSettle(find.text('Puzzle sets'));
    expect(find.text('You have no sets of puzzles yet.'), findsOneWidget);
    expect(find.textContaining('until you remember them for good'), findsOneWidget);

    await tester.tapAndSettle(find.text('Create a set'));
    await tester.tapLine('About');
    await tester.tapAndSettle(find.text('Mate in 1'));
    await tester.tapAndSettle(find.text('Mate in 2'));
    expect(find.text('Only 40 puzzles fit, so the set gets no more.'), findsOneWidget);
    await tester.tapLine('How many');
    await tester.tapAndSettle(find.text('25'));

    Future<void> slide(int index, int step) async {
      final slider = tester.widget<Slider>(find.byType(Slider, skipOffstage: false).at(index));
      slider.onChanged!(step.toDouble());
      await tester.pumpAndSettle();
      slider.onChangeEnd!(step.toDouble());
      await tester.pumpAndSettle();
    }

    // People choose how much there is on a day, and how many they learn at the same time follows.
    expect(find.text('About 8 puzzles'), findsOneWidget);
    await tester.tapLine('Each day');
    expect(find.textContaining('while fewer than 50 come back'), findsOneWidget);
    await slide(0, 1);
    expect(find.text('About 3 puzzles'), findsNWidgets(2));
    expect(find.textContaining('while fewer than 20 come back'), findsOneWidget);
    await tester.tapLine('Each day');

    await tester.tapLine('More: name, where they come from, the plan');
    expect(find.textContaining('after 5, 15, 37 and 80 days', skipOffstage: false), findsOneWidget);
    await slide(0, 1);
    await slide(1, 4);
    expect(find.textContaining('after 5, 15', skipOffstage: false), findsNothing);
    await tester.tapAndSettle(tester.button('Create and start'));
    await tester.letOtherSideMove();
    expect(find.text('1 of 10'), findsOneWidget);
    expect(find.text('You have not seen this one yet.'), findsOneWidget);

    expect(tester.set.name, 'Mate in 1, Mate in 2');
    expect(tester.set.themes, {PuzzleTheme.mateIn1, PuzzleTheme.mateIn2});
    expect(tester.set.size, 25);
    // More is repeated for that, so fewer are learned at the same time, and a day stays as it was.
    expect(tester.set.plan, const SpacedPlan(atOnce: 15, inOneGo: 10, recall: 90));
    await tester.tapAndSettle(find.byTooltip('Stop training'));
    expect(find.text('10 new'), findsOneWidget);
    // There is nothing to say yet about how it goes.
    expect(find.text('How much you remember'), findsNothing);
  });

  testWidgets('asks for no more on a day than belongs to it', (tester) async {
    await tester.startWith();
    await tester.openSet(
      {
        for (var i = 0; i < 3; i++) 'p$i': [knew(9)],
      },
      puzzles: [for (var i = 0; i < 12; i++) shortPuzzle('p$i')],
      plan: const SpacedPlan(inOneGo: 5, atOnce: 10),
    );
    expect(find.text('3 to repeat, 2 new'), findsOneWidget);
    expect(find.text('Then it is enough for today. 5 more new ones wait.'), findsOneWidget);
    await tester.tapButton('Start');
    for (var number = 1; number <= 5; number++) {
      expect(find.textContaining('$number of 5'), findsOneWidget);
      await tester.solve();
      await tester.tapButton(number == 5 ? 'Finish' : 'Next puzzle');
    }
    await tester.tapAndSettle(tester.button('Finish'));

    expect(find.text('Enough for today'), findsOneWidget);
    // Three are known by now, which makes room for others.
    expect(find.text('7 more new ones wait.'), findsOneWidget);
    expect(tester.button('Start'), findsNothing);
    await tester.openAt('/training/sets');
    expect(find.text('Enough for today'), findsOneWidget);
    await tester.openAt('/training/spaced/set');
    // Whoever wants more gets it all the same.
    await tester.tapAndSettle(find.widgetWithText(OutlinedButton, 'Learn 5 new ones'));
    await tester.letOtherSideMove();
    expect(find.text('1 of 5'), findsOneWidget);
    expect(find.text('You have not seen this one yet.'), findsOneWidget);
  });

  testWidgets('goes through what is due, and then new puzzles', (tester) async {
    await tester.startWith();
    await tester.openSet({
      'c': [knew(6)],
    });
    expect(find.text('1 to repeat, 2 new'), findsOneWidget);
    await tester.tapButton('Start');
    expect(find.text('1 of 3'), findsOneWidget);
    expect(find.text('Seen once. Last time you knew it.'), findsOneWidget);
    expect(find.text('counts as missed'), findsOneWidget);
    expect(find.byIcon(Icons.timer_outlined), findsOneWidget);
    await tester.solve();
    expect(find.textContaining('That is quick, so it stays away for longer.'), findsOneWidget);
    expect(find.textContaining('It comes back in'), findsOneWidget);
    // It stays until the user has read that.
    await tester.pump(const Duration(seconds: 5));
    expect(find.text('1 of 3'), findsOneWidget);
    await tester.tapButton('Next puzzle');

    expect(find.text('2 of 3'), findsOneWidget);
    expect(find.text('You have not seen this one yet.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 70));
    await tester.solve();
    expect(find.textContaining('That is slow, so it comes back sooner.'), findsOneWidget);
    expect(find.text('It comes back in 2 days.'), findsOneWidget);
    await tester.tapButton('Next puzzle');

    // A wrong move counts at once.
    await tester.tapMoves(['d1d7']);
    expect(tester.set['b']!.last!.event, SpacedEvent.missed);
    expect(find.text('It comes once more in this training, and again tomorrow.'), findsOneWidget);
    // It is counted apart, so that the end stays where it was.
    expect(find.text('3 of 3, and 1 again'), findsOneWidget);
    // It was the move, and a hint costs nothing any more.
    expect(find.text('Missed, because of the hint'), findsNothing);
    expect(find.text('counts as missed'), findsNothing);
    await tester.pressButton('Try again');
    await tester.solve();
    expect(find.text('That is how it goes.'), findsOneWidget);
    await tester.tapButton('Next puzzle');

    expect(find.text('Once more: 1 of 1'), findsOneWidget);
    expect(find.text('Once more, to get it right. This time nothing is counted.'), findsOneWidget);
    expect(find.text('counts as missed'), findsNothing);
    await tester.solve();
    expect(find.text('2 found, 1 missed'), findsOneWidget);
    expect(find.text('It comes back tomorrow.'), findsOneWidget);
    // That was only to try it again.
    expect(tester.set['b']!.log, hasLength(1));
    await tester.tapButton('Finish');

    expect(find.text('You knew 2 of 3 at once.'), findsOneWidget);
    expect(find.text('New puzzles'), findsOneWidget);
    expect(find.text('Tomorrow'), findsOneWidget);
    expect(find.text('In 2 to 7 days'), findsOneWidget);
    expect(find.text('Later'), findsOneWidget);
    await tester.tapAndSettle(tester.button('Finish'));
    expect(find.text('Nothing to repeat today'), findsOneWidget);
    expect(find.text('1 comes back tomorrow.'), findsOneWidget);
    expect(find.text('You have begun all puzzles of this set.'), findsOneWidget);
  });

  testWidgets('a hint counts as missed, and closing changes nothing about that', (tester) async {
    await tester.startWith();
    await tester.openSet({}, below: '/train');
    expect(find.text('counts as missed'), findsOneWidget);
    await tester.pressButton('Hint');
    expect(tester.set['a']!.last!.event, SpacedEvent.missed);
    void expectReason() {
      expect(find.text('Missed, because of the hint'), findsOneWidget);
      expect(find.text('It comes once more in this training, and again tomorrow.'), findsOneWidget);
    }

    expectReason();
    await tester.solve();
    expect(find.text('Found, with a hint.'), findsOneWidget);
    expectReason();
    await tester.tapAndSettle(find.byTooltip('Stop training'));
    expect(find.text('2 new'), findsOneWidget);
    expect(tester.set['a']!.log, hasLength(1));
  });

  testWidgets('has an end, and goes on if the user wants that', (tester) async {
    await tester.startWith();
    await tester.openSet(
      {
        'a': [missed(1)],
        'b': [missed(1)],
      },
      plan: const SpacedPlan(inOneGo: 1, atOnce: 2),
      below: '/train',
    );
    await tester.solve();
    await tester.tapButton('Finish');
    expect(find.text('You knew 1 of 1 at once.'), findsOneWidget);
    await tester.tapButton('1 more');
    expect(find.text('1 of 1'), findsOneWidget);
    await tester.solve();
    await tester.tapButton('Finish');
    // Two are being learned, and that is enough.
    await tester.tapAndSettle(tester.button('Finish'));
    expect(find.textContaining('You are learning 2 puzzles at the moment.'), findsOneWidget);
    await tester.tapAndSettle(find.widgetWithText(OutlinedButton, 'Learn 1 new one'));
    await tester.letOtherSideMove();
    expect(find.text('1 of 1'), findsOneWidget);
    await tester.solve();
    await tester.tapButton('Finish');
    expect(tester.set.fresh, isEmpty);

    // Whoever comes back to that page has nothing to do there.
    await tester.openAt('/training');
    await tester.openAt('/training/spaced/set/more');
    expect(find.text('Nothing to repeat today. Well done!'), findsOneWidget);
    await tester.tapAndSettle(tester.button('Finish'));
    expect(find.text('Nothing to repeat today'), findsOneWidget);
  });

  testWidgets('goes on by itself, and has no clock, if the user wants that', (tester) async {
    await tester.startWith();
    await tester.container().read(spacedGoesOnProvider.notifier).select(true);
    await tester.container().read(spacedClockProvider.notifier).select(false);
    await tester.openSet({}, below: '/train');
    expect(find.byIcon(Icons.timer_outlined), findsNothing);
    await tester.solve();
    await tester.pump(const Duration(seconds: 2));
    await tester.letOtherSideMove();
    expect(find.text('2 of 3'), findsOneWidget);
  });

  testWidgets('what takes too long counts as missed', (tester) async {
    await tester.startWith();
    await tester.openSet({}, plan: const SpacedPlan(limit: 90), below: '/train');
    await tester.pump(const Duration(seconds: 100));
    await tester.solve();
    expect(find.textContaining('More than 1 min 30 s counts as missed.'), findsOneWidget);
    expect(find.text('It comes once more in this training, and again tomorrow.'), findsOneWidget);
    expect(tester.set['a']!.last!.event, SpacedEvent.missed);
  });

  testWidgets('says what keeps slipping, and lets the user leave it out', (tester) async {
    await tester.startWith();
    await tester.openSet(
      {
        'a': [knew(9), missed(8), knew(7)],
      },
      plan: const SpacedPlan(slips: 2),
      below: '/train',
    );
    await tester.tapMoves(['d1d7']);
    expect(find.textContaining('You have forgotten it 2 times.'), findsOneWidget);
    await tester.tapAndSettle(find.text('Leave it out'));
    expect(tester.set['a']!.isLeftOut, isTrue);
    expect(find.textContaining('it is left out from now on'), findsOneWidget);
    expect(find.text('Leave it out'), findsNothing);
    // Then it does not come once more either.
    await tester.pressButton('Try again');
    await tester.solve();
    for (final (number, next) in [(2, 'Next puzzle'), (3, 'Next puzzle')]) {
      await tester.tapButton(next);
      expect(find.text('$number of 3'), findsOneWidget);
      await tester.solve();
    }
    await tester.tapButton('Finish');
    expect(find.text('You knew 2 of 3 at once.'), findsOneWidget);
    expect(find.text('Left out'), findsOneWidget);
    expect(find.text('Tomorrow'), findsNothing);
  });

  testWidgets('leaves out by itself what keeps slipping, if the user wants that', (tester) async {
    await tester.startWith();
    await tester.openSet(
      {
        'a': [knew(9), missed(8), knew(7)],
      },
      puzzles: [_three.first],
      plan: const SpacedPlan(slips: 2, leavesOut: true),
      below: '/train',
    );
    await tester.tapMoves(['d1d7']);
    expect(find.textContaining('You have forgotten it 2 times, so it is left out'), findsOneWidget);
    await tester.pressButton('Try again');
    await tester.solve();
    // It does not come once more.
    await tester.tapButton('Finish');
    expect(find.text('Left out'), findsOneWidget);
    await tester.tapAndSettle(tester.button('Finish'));
    expect(find.text('Nothing to repeat today'), findsOneWidget);
    await tester.openAt('/training/spaced');
    expect(find.text('Nothing comes back any more'), findsOneWidget);
  });

  testWidgets('shows whether it works', (tester) async {
    await tester.startWith(screen: Screens.desktop);
    final puzzles = [
      for (var i = 0; i < 30; i++) shortPuzzle('s$i', rating: 1000 + i),
      longPuzzle('l', rating: 1500),
    ];
    await tester.openSet(
      {
        for (var i = 0; i < 10; i++) 's$i': [knew(40), knew(34), knew(19), knew(i)],
        for (var i = 10; i < 20; i++) 's$i': [knew(9), i.isEven ? missed(3) : knew(3)],
        'l': [knew(170), knew(2), knew(1), knew(0)],
      },
      puzzles: puzzles,
      themes: const {},
    );
    expect(find.textContaining('Mixed · 31 puzzles'), findsOneWidget);
    // Those that were missed three days ago are due.
    expect(find.text('5 to repeat, 10 new'), findsOneWidget);
    expect(find.text('Then it is enough for today.'), findsOneWidget);
    expect(find.text('11 known, 10 being learned, 10 new', findRichText: true), findsOneWidget);
    await tester.tapAndSettle(find.text('11 known, 10 being learned, 10 new', findRichText: true));
    for (final (label, count) in [
      ('Mastered', '1'),
      ('Known  away for 3 weeks or more', '10'),
      ('Being learned  back within 3 weeks', '10'),
      ('New', '10'),
    ]) {
      expect(
        find.descendant(
          of: find.ancestor(
            of: find.textContaining(label, findRichText: true),
            matching: find.byType(Row),
          ),
          matching: find.text(count),
        ),
        findsWidgets,
        reason: label,
      );
    }
    expect(find.byType(ColumnChart), findsOneWidget);
    expect(find.bySemanticsLabel('Today: 5 puzzles'), findsOneWidget);
    // Nothing keeps slipping, so nothing is said about it.
    expect(find.text('Look'), findsNothing);
    expect(find.text('Weakest: Mate in 1'), findsOneWidget);
    await tester.tapLine('By theme');
    expect(find.text('Mate in 2', skipOffstage: false), findsOneWidget);
    await tester.tapLine('Your days with this set');
    expect(find.byType(DayGrid, skipOffstage: false), findsOneWidget);

    // 28 of 33 is 85%, and that is the aim.
    expect(find.text('85%, as planned'), findsOneWidget);
    await tester.tapLine('How much you remember');
    expect(find.byType(DayGrid, skipOffstage: false), findsNothing);
    expect(find.textContaining('That is what you aim for', skipOffstage: false), findsOneWidget);
    expect(find.bySemanticsLabel('8–21 days: 20 of 20 known', skipOffstage: false), findsOneWidget);
    expect(find.text('91+', skipOffstage: false), findsOneWidget);

    // Every sentence about it has its turn.
    void aimFor(int recall) => tester
        .container()
        .read(spacedProvider.notifier)
        .change(
          'set',
          name: 'Set',
          plan: SpacedPlan(recall: recall),
        );
    aimFor(92);
    await tester.pumpAndSettle();
    expect(find.textContaining('less than you aim for', skipOffstage: false), findsOneWidget);
    expect(find.text('85%, less than planned', skipOffstage: false), findsOneWidget);
    aimFor(75);
    await tester.pumpAndSettle();
    expect(find.textContaining('more than you aim for', skipOffstage: false), findsOneWidget);
    expect(find.text('85%, more than planned', skipOffstage: false), findsOneWidget);
  });

  testWidgets('says that there is too little to say something', (tester) async {
    await tester.startWith(screen: Screens.desktop);
    await tester.openSet({
      'a': [knew(0)],
    });
    await tester.tapLine('How much you remember');
    expect(find.textContaining('As soon as puzzles come back'), findsOneWidget);
    expect(find.byType(ColumnChart), findsOneWidget);
    await tester.openAt('/training/sets');
    tester.container().read(spacedProvider.notifier).delete('set');
    await tester.pumpAndSettle();
    addSpacedSet(
      tester.container().read(databaseProvider),
      [shortPuzzle('x')],
      now: _now,
      id: 'other',
      log: {
        'x': [knew(120), knew(0)],
      },
    );
    tester.container().invalidate(spacedProvider);
    await tester.openAt('/training/spaced/other');
    expect(find.text('100%, so far'), findsOneWidget);
    await tester.tapLine('How much you remember');
    expect(find.text('100% (1 of 1)'), findsOneWidget);
    expect(find.text('A few more, and this number means something.'), findsOneWidget);
    // It is away for longer than that.
    expect(find.text('Nothing comes back in the next seven days.'), findsOneWidget);
  });

  testWidgets('lets the user decide about puzzles that keep slipping', (tester) async {
    await tester.startWith(screen: Screens.desktop);
    final slips = [knew(9), missed(8), knew(7), missed(6)];
    await tester.openSet({'a': slips, 'b': slips}, plan: const SpacedPlan(slips: 2));
    expect(find.text('2 puzzles keep slipping'), findsOneWidget);
    await tester.tapLine('Leave them out, or begin again');
    expect(find.text('Forgotten twice', skipOffstage: false), findsNWidgets(2));
    Future<void> choose(String action) async {
      final menu = find.descendant(
        of: find.byType(ReviewedPuzzleRow).first,
        matching: find.byTooltip('More'),
      );
      await tester.ensureVisible(menu);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(menu);
      await tester.tapAndSettle(find.widgetWithText(MenuItemButton, action));
    }

    await choose('Leave it out');
    expect(tester.set.leftOut.single.puzzle.id, 'a');
    expect(find.text('1 puzzle keeps slipping'), findsOneWidget);
    await tester.tapAndSettle(find.text('Undo'));
    expect(tester.set.leftOut, isEmpty);

    await choose('Begin again as a new puzzle');
    expect(tester.set['a']!.stage, SpacedStage.fresh);
    expect(find.text('Forgotten twice'), findsOneWidget);
    await choose('Leave it out');
    // Nothing is left to decide about, and that one can be found further below.
    expect(find.textContaining('slipping'), findsNothing);
    await tester.tapLine('Left out');
    await choose('Take it in again');
    expect(tester.set['b']!.isLeftOut, isFalse);
    expect(tester.set['b']!.slips, 0);
    expect(find.text('Left out'), findsNothing);
  });

  testWidgets('shows such a puzzle again without the clock', (tester) async {
    await tester.startWith();
    await tester.openSet({
      'a': [knew(9), missed(8)],
      'b': [knew(9), (1, SpacedEvent.paused, seconds: 0)],
    }, plan: const SpacedPlan(slips: 1));
    await tester.tapAndSettle(tester.button('Look'));
    await tester.letOtherSideMove();
    expect(find.text('Puzzle 1 of 1'), findsOneWidget);
    expect(find.byIcon(Icons.timer_outlined), findsNothing);
    await tester.solve();
    expect(tester.set['a']!.log, hasLength(2));
    await tester.tapAndSettle(tester.button('Back to the set'));
    expect(find.text('Forks'), findsOneWidget);
    await tester.tapLine('Leave it out, or begin again');
    await tester.tapAndSettle(find.text('Forgotten once'));
    expect(find.text('Puzzle 1 of 1'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    // Back leads to the page of the set, and not away from it.
    expect(find.text('Puzzle 1 of 1'), findsNothing);
    expect(find.text('1 puzzle keeps slipping'), findsOneWidget);
    // What was left out can be looked at too.
    await tester.tapLine('Left out');
    await tester.tapAndSettle(find.text('Left out').last);
    expect(find.text('Puzzle 1 of 1'), findsOneWidget);
    await tester.letOtherSideMove();
  });

  testWidgets('everything about a set can be changed later', (tester) async {
    await tester.startWith(screen: const Size(700, 2400));
    await tester.openSet({
      'a': [knew(0)],
    });
    await tester.tapAndSettle(find.byTooltip('More'));
    await tester.tapAndSettle(find.text('Options'));
    SpacedPlan plan() => tester.set.plan;
    await tester.enterText(find.byType(TextField), ' ');
    await tester.enterText(find.byType(TextField), 'Every morning');

    // What matters most is in sight, and the rest is not.
    expect(find.byType(Slider), findsNWidgets(3));
    final daily = tester.widget<Slider>(find.byType(Slider).first);
    daily.onChangeEnd!(daily.max);
    await tester.pumpAndSettle();
    expect(find.text('Each day  About 30 puzzles', findRichText: true), findsOneWidget);
    // One training has to be long enough for that.
    expect((plan().atOnce, plan().inOneGo), (200, 30));
    await tester.tapLine('More: days off, the order, your time');

    await tester.tapAndSettle(find.text('Tuesday'));
    expect(plan().daysOff, [DateTime.tuesday]);
    expect(tester.set['a']!.dueOn!.weekday, DateTime.wednesday);
    for (final day in ['Sunday', 'Monday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']) {
      await tester.tapAndSettle(find.text(day));
    }
    // One of them has to stay.
    expect(plan().daysOff, [1, 2, 3, 4, 5, 7]);
    await tester.tapAndSettle(find.text('Monday'));
    expect(plan().daysOff, [2, 3, 4, 5, 7]);

    await tester.tapAndSettle(find.text('Easiest first'));
    await tester.tapAndSettle(find.text('In between'));
    expect((plan().order, plan().newPlace), (DueOrder.easiestFirst, NewPlace.between));

    for (final (index, step) in [(3, 1), (4, 3), (5, 3), (6, 0), (7, 0)]) {
      final slider = tester.widget<Slider>(find.byType(Slider).at(index));
      slider.semanticFormatterCallback!(step.toDouble());
      slider.onChangeEnd!(step.toDouble());
      await tester.pumpAndSettle();
    }
    expect((plan().quick, plan().slow, plan().limit), (5, 90, 120));
    expect((plan().longest, plan().slips), (30, 3));
    for (final text in [
      'up to 5 s',
      'more than 1 min 30 s',
      'more than 2 min',
      '1 month',
      'when it was forgotten 3 times',
    ]) {
      expect(find.textContaining(text, findRichText: true), findsOneWidget, reason: text);
    }
    await tester.tapAndSettle(find.text('Leave out what keeps slipping'));
    expect(plan().leavesOut, isTrue);
    await tester.tapAndSettle(find.textContaining('Go on by itself'));
    await tester.tapAndSettle(find.textContaining('Show the clock'));
    expect(tester.container().read(spacedGoesOnProvider), isTrue);
    expect(tester.container().read(spacedClockProvider), isFalse);

    await tester.tapAndSettle(find.byTooltip('Back to the set'));
    expect(find.text('Every morning'), findsOneWidget);
  });

  testWidgets('a set can be deleted, and comes back if that was a mistake', (tester) async {
    await tester.startWith();
    await tester.openSet({
      'a': [knew(1)],
    });
    await tester.tapAndSettle(find.byTooltip('More'));
    await tester.tapAndSettle(find.text('Delete the set'));
    expect(find.text('You have no sets of puzzles yet.'), findsOneWidget);
    await tester.tapAndSettle(find.text('Undo'));
    expect(find.text('Forks'), findsOneWidget);
    expect(find.text('2 new'), findsOneWidget);
    await tester.tapAndSettle(find.text('New set'));
    expect(find.text('Create and start'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Back to your sets'));
    await tester.tapAndSettle(find.text('Forks'));
    await tester.tapAndSettle(find.byTooltip('Back to your sets'));

    for (final path in ['', '/options', '/train']) {
      await tester.openAt('/training/spaced/gone$path');
      expect(find.text('This set is no longer there.'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back to your sets'));
      expect(find.text('Forks'), findsOneWidget);
    }
  });

  testWidgets('what is due is trained with everything else that is due today', (tester) async {
    await tester.startWith(screen: const Size(412, 1600));
    await tester.openSet({
      'a': [knew(9)],
      'b': [knew(8)],
    });
    await tester.openAt('/training');
    expect(find.text('2 to repeat today'), findsOneWidget);
    expect(find.text('2 to repeat, 1 new'), findsOneWidget);
    expect(find.text('2 puzzles from your sets'), findsOneWidget);
    await tester.tapButton('Start');
    expect(find.text('1 of 2 · Spaced repetition'), findsOneWidget);
    await tester.tapMoves(['d1d7']);
    // Here, it does not come once more.
    expect(find.text('It comes back tomorrow.'), findsOneWidget);
    await tester.pressButton('Try again');
    await tester.solve();
    await tester.tapButton('Next');
    await tester.solve();
    await tester.tapButton('Finish');
    expect(find.text('You knew 1 of 2 at once. 1 comes back tomorrow.'), findsOneWidget);
    await tester.tapAndSettle(find.text('Enough for today'));
    expect(find.text('1 new'), findsOneWidget);
  });

  testWidgets('the page of all sets says how far each is', (tester) async {
    await tester.startWith();
    await tester.openSet({
      for (final puzzle in _three) puzzle.id: [knew(60), knew(55), knew(40), knew(3)],
    });
    await tester.openAt('/training/sets');
    expect(find.text('100%'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('3 of 3 known')), findsOneWidget);
    expect(find.textContaining(RegExp('back in [23] months')), findsOneWidget);
  });

  test('says when something comes back as somebody would say it', () {
    final l10n = AppLocalizationsEn();
    expect(
      [
        for (final days in [0, 1, 2, 20, 21, 45, 63, 365, 699, 720, 1100]) whenInWords(l10n, days),
      ],
      [
        'today',
        'tomorrow',
        'in 2 days',
        'in 20 days',
        'in 3 weeks',
        'in 6 weeks',
        'in 2 months',
        'in 12 months',
        'in 23 months',
        'in 2 years',
        'in 3 years',
      ],
    );
  });
}
