import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/features/training/new_set_screen.dart';
import 'package:rooklab/features/training/set_words.dart';
import 'package:rooklab/features/training/theme_chips.dart';
import 'package:rooklab/features/training/training_screen.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

import '../support/app.dart';
import '../support/exercises.dart';
import '../support/puzzles.dart';
import '../support/spaced.dart';
import '../support/woodpecker.dart';

final _now = DateTime(2026, 12, 31, 12);

final _puzzles = [for (var i = 0; i < 12; i++) shortPuzzle('p$i', rating: 900 + i)];

extension on WidgetTester {
  Future<void> startWith({Size screen = Screens.phone}) => startApp(
    screen: screen,
    onBoard: false,
    overrides: [
      clockProvider.overrideWithValue(() => _now),
      puzzlesProvider.overrideWith((ref) async => _puzzles),
    ],
  );

  /// Adds sets that begin with what they are called.
  void addSets({
    Map<String, Map<String, List<Happened>>> spaced = const {},
    Map<String, List<List<Went>>> woodpecker = const {},
    WoodpeckerPlan plan = usualPlan,
  }) {
    final database = container().read(databaseProvider);
    for (final MapEntry(key: name, value: log) in spaced.entries) {
      addSpacedSet(database, _puzzles, name: name, log: log, now: _now, id: name);
    }
    for (final MapEntry(key: name, value: cycles) in woodpecker.entries) {
      addSet(
        database,
        _puzzles.take(3).toList(),
        name: name,
        cycles: cycles,
        plan: plan,
        now: _now,
      );
    }
    container()
      ..invalidate(spacedProvider)
      ..invalidate(woodpeckerProvider);
  }

  String get location => container().read(routerProvider).state.uri.toString();

  Finder button(String text) => find.widgetWithText(FilledButton, text);

  /// Whether the user can see all of it and tap it.
  bool isInSight(Finder finder) =>
      (Offset.zero & view.physicalSize / view.devicePixelRatio).contains(
        getRect(finder).bottomRight,
      ) &&
      finder.hitTestable().evaluate().isNotEmpty;
}

void main() {
  testWidgets('all sets are on one page, and what waits comes first', (tester) async {
    await tester.startWith();
    tester.addSets(
      spaced: {
        'Later': {
          for (final puzzle in _puzzles) puzzle.id: [knew(1)],
        },
        'New': {},
        'Due': {
          for (final puzzle in _puzzles.take(3)) puzzle.id: [missed(1)],
        },
      },
      woodpecker: {
        'Rests': [
          [1, 1, 1],
        ],
        'Open': [
          [1, null, null],
        ],
      },
    );
    await tester.openAt('/training/sets');
    final names = ['Due', 'Open', 'New', 'Later', 'Rests'];
    final places = [for (final name in names) tester.getTopLeft(find.text(name)).dy];
    expect(places, [...places]..sort());

    for (final text in [
      'Spaced repetition, 12 puzzles',
      'Woodpecker, 3 puzzles',
      '3 to repeat, 9 new',
      'Not begun',
      'Cycle 1: 1 of 3 done',
      'Cycle 2 begins tomorrow',
    ]) {
      expect(find.text(text), findsAtLeast(1), reason: text);
    }
    // Only where there is something to do now.
    expect(find.byType(FilledButton), findsNWidgets(3));
    expect(find.bySemanticsLabel('Start: Due'), findsOneWidget);
    expect(find.bySemanticsLabel('Go on: Open'), findsOneWidget);

    // The rest of the row leads to the page of the set, and back leads here.
    await tester.tapAndSettle(find.text('Rests'));
    expect(find.text('Cycle 1 is done'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Back to your sets'));
    expect(tester.location, '/training/sets');
    await tester.tapAndSettle(find.text('Due'));
    expect(tester.location, '/training/spaced/Due');
    // So does the back button of the system, and then to the training.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Puzzle sets'), findsOneWidget);
    expect(find.text('Rests'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(TrainingScreen), findsOneWidget);

    await tester.openAt('/training/sets');
    await tester.tapAndSettle(find.bySemanticsLabel('Start: Due'));
    await tester.letOtherSideMove();
    expect(tester.location, '/training/spaced/Due/train');
    expect(find.text('1 of 12'), findsOneWidget);
  });

  testWidgets('the training page says what waits in both kinds of sets', (tester) async {
    await tester.startWith();
    Future<void> expectStatus(String status) async {
      await tester.openAt('/training');
      expect(find.text(status), findsOneWidget);
    }

    tester.addSets(
      woodpecker: {
        'Old': [
          [1, 1, 1],
        ],
      },
      plan: (cycles: 1, goal: 50, breakDays: 1, order: CycleOrder.same),
    );
    await expectStatus('All cycles are done');
    tester.addSets(
      spaced: {
        'Later': {
          for (final puzzle in _puzzles) puzzle.id: [knew(1)],
        },
      },
    );
    await expectStatus('12 come back in 4 days');
    tester.addSets(
      woodpecker: {
        'Rests': [
          [1, 1, 1],
        ],
      },
    );
    await expectStatus('Rests: Cycle 2 begins tomorrow');
    tester.addSets(
      spaced: {
        'Due': {
          for (final puzzle in _puzzles.take(3)) puzzle.id: [missed(1)],
        },
      },
    );
    await expectStatus('3 to repeat, 9 new');
    tester.addSets(woodpecker: {'New': []});
    await expectStatus('3 to repeat, 9 new, 1 cycle');
  });

  testWidgets('a set that will never come back has nothing to say', (tester) async {
    await tester.startWith();
    tester.addSets(
      spaced: {
        'Out': {
          for (final puzzle in _puzzles) puzzle.id: [knew(3), (1, SpacedEvent.paused, seconds: 0)],
        },
      },
    );
    await tester.openAt('/training');
    expect(find.text('Nothing comes back any more'), findsOneWidget);
    await tester.openAt('/training/sets');
    expect(find.text('Nothing comes back any more'), findsOneWidget);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('the addresses that there were lead to the same as before', (tester) async {
    await tester.startWith();
    for (final kind in ['woodpecker', 'spaced']) {
      await tester.openAt('/training/$kind');
      expect(tester.location, '/training/sets');
      expect(find.text('You have no sets of puzzles yet.'), findsOneWidget);
      await tester.openAt('/training/$kind/new');
      expect(tester.location, '/training/sets/new?method=$kind');
      expect(
        tester.widget<NewSetScreen>(find.byType(NewSetScreen)).method,
        SetMethod.values.byName(kind),
      );
      expect(find.text(kind == 'spaced' ? 'Each day' : 'How often'), findsOneWidget);
    }
  });

  group('a new set', () {
    testWidgets('needs no choice at all', (tester) async {
      await tester.startWith();
      await tester.openAt('/training/sets');
      await tester.tapAndSettle(find.text('Create a set'));
      await tester.tapAndSettle(tester.button('Create and start'));
      await tester.letOtherSideMove();
      expect(find.text('1 of 12'), findsOneWidget);
      expect(find.text('You have not seen this one yet.'), findsOneWidget);
      final set = tester.container().read(spacedProvider).single;
      expect((set.name, set.plan), ('Mixed puzzles', const SpacedPlan()));
      await tester.tapAndSettle(find.byTooltip('Stop training'));
      expect(tester.location, '/training/spaced/${set.id}');

      // One for the other method has another name, although it has the same puzzles.
      await tester.openAt('/training/sets/new');
      await tester.tapAndSettle(find.text('See them at once'));
      await tester.tapAndSettle(tester.button('Create and start'));
      await tester.letOtherSideMove();
      expect(tester.container().read(woodpeckerProvider).single.name, 'Mixed puzzles 2');
    });

    for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
      testWidgets('has its button in sight on a $name', (tester) async {
        await tester.startWith(screen: screen);
        await tester.openAt('/training/sets/new');
        final button = tester.button('Create and start');
        final count = find.text('Only 12 puzzles fit, so the set gets no more.');
        expect(tester.isInSight(button), isTrue);
        expect(tester.isInSight(count), isTrue);
        await tester.tapLine('About');
        expect(tester.isInSight(button), isTrue);
        expect(tester.isInSight(count), isTrue);
        // What was opened is in sight as well.
        expect(tester.isInSight(find.text('Mixed').last), isTrue);
      });
    }

    testWidgets('says the puzzle rating only once it says something', (tester) async {
      await tester.startWith();
      final table = TrainingTable(tester.container().read(databaseProvider));
      void solve(int from, int to) {
        for (var i = from; i < to; i++) {
          table.addAttempt((
            kind: TrainingKind.puzzle,
            item: 'done$i',
            isSolved: true,
            rating: 1000 + 10 * i,
            doneAt: DateTime(2026, 12, 1, 9, i),
          ), id: 'done$i');
        }
        tester.container().read(trainingProvider.notifier).refresh();
      }

      solve(0, 9);
      await tester.openAt('/training/sets/new');
      await tester.tapLine('How hard');
      expect(find.textContaining('comes after one more puzzle.'), findsOneWidget);
      solve(9, 10);
      await tester.pumpAndSettle();
      expect(find.text('Your puzzle rating is 1090.'), findsOneWidget);
    });

    testWidgets('keeps what was chosen when a phone is turned', (tester) async {
      await tester.startWith();
      await tester.openAt('/training/sets/new');
      await tester.tapLine('How many');
      await tester.tapAndSettle(find.text('25'));
      tester.resizeTo(Screens.phoneSideways);
      await tester.pumpAndSettle();
      expect(find.text('25 puzzles'), findsOneWidget);
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '25')).selected, isTrue);
    });
  });

  test('every theme is in one group', () {
    final themes = [for (final group in ThemeGroup.values) ...group.themes];
    expect(themes, hasLength(PuzzleTheme.values.length));
    expect(themes.toSet(), PuzzleTheme.values.toSet());
  });
}
