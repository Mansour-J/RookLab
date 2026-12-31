// What the user has done, how it went, and the way from there to practice.
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/widgets.dart' show Scrollable, Size, Text;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/design/line_chart.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/progress_screen.dart';
import 'package:rooklab/features/training/puzzle_screen.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/features/training/themes_screen.dart';
import 'package:rooklab/features/training/training_screen.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';
import 'package:rooklab/training/woodpecker.dart';

import '../support/app.dart';
import '../support/exercises.dart';
import '../support/games.dart';
import '../support/puzzles.dart';
import '../support/spaced.dart';
import '../support/woodpecker.dart';

final _now = DateTime(2026, 12, 31, 12);

/// High enough to see everything at once.
const _highPhone = Size(412, 2000);

extension on WidgetTester {
  Training get training => container().read(trainingProvider.notifier);

  Future<void> start({Size screen = _highPhone}) => startApp(
    screen: screen,
    onBoard: false,
    overrides: [clockProvider.overrideWithValue(() => _now)],
  );

  /// So many puzzles about a [theme], of which the first ones were solved. They were done so many days ago.
  void addTries(PuzzleTheme theme, int solved, int count, {int daysAgo = 0}) {
    final table = TrainingTable(container().read(databaseProvider));
    for (var i = 0; i < count; i++) {
      final id = '${theme.name}$daysAgo-$i';
      table.addAttempt(
        (
          kind: TrainingKind.puzzle,
          item: id,
          isSolved: i < solved,
          rating: 1000 + 10 * i,
          doneAt: DateTime(_now.year, _now.month, _now.day - daysAgo, 9, i),
        ),
        id: id,
        themes: theme.name,
      );
    }
    training.refresh();
  }

  void addSets() {
    final database = container().read(databaseProvider);
    addSet(
      database,
      [for (var i = 0; i < 4; i++) shortPuzzle('w$i')],
      cycles: [
        [3, 3, 3, -3],
        [3, null, null, null],
      ],
      now: _now,
    );
    addSpacedSet(
      database,
      [for (var i = 0; i < 3; i++) shortPuzzle('s$i')],
      log: {
        's0': [knew(60), knew(55), knew(40), knew(3)],
        's1': [missed(1)],
      },
      now: _now,
    );
    container()
      ..invalidate(woodpeckerProvider)
      ..invalidate(spacedProvider);
    training.refresh();
  }

  /// What stands beside a [label].
  String valueOf(String label) => widget<StatisticsRow>(
    find.byWidgetPredicate((it) => it is StatisticsRow && it.label == label),
  ).value;

  List<double>? get places => widget<LineChart>(find.byType(LineChart)).at;
}

void main() {
  testWidgets('says what will be here as long as nothing is, and how to begin', (tester) async {
    await tester.start(screen: Screens.phone);
    await tester.tapAndSettle(find.text('Progress'));
    expect(find.textContaining('It begins with your first puzzle.'), findsOneWidget);
    expect(find.textContaining('0'), findsNothing);
    await tester.tapAndSettle(find.text('Solve puzzles'));
    expect(find.byType(PuzzleScreen), findsOneWidget);
  });

  testWidgets('counts the puzzles of sets, without a rating for them', (tester) async {
    await tester.start();
    tester.addSets();
    await tester.openAt('/training/progress');
    // Five in Woodpecker, and five that come back.
    expect(find.text('Puzzles solved'), findsOneWidget);
    expect(find.text('8 of 10'), findsOneWidget);
    expect(find.text('Your puzzle rating'), findsNothing);
    expect(find.byType(LineChart), findsNothing);
    expect(find.text('0 of 0'), findsNothing);
    // Of the last cycle that is over, and those that the user would still know after some weeks.
    expect(find.text('What you know'), findsOneWidget);
    expect(tester.valueOf('Puzzle sets'), '4 of 7');
    expect(find.text('Openings'), findsNothing);
  });

  testWidgets('waits with the rating until it says something', (tester) async {
    await tester.start();
    tester.addTries(PuzzleTheme.fork, 4, 9);
    await tester.openAt('/training/progress');
    expect(find.text('4 of 9'), findsWidgets);
    expect(find.text('Your puzzle rating'), findsNothing);
    expect(find.byType(LineChart), findsNothing);
    expect(
      find.text('RookLab is still finding your level. Your rating comes after one more puzzle.'),
      findsOneWidget,
    );

    tester.addTries(PuzzleTheme.pin, 1, 1);
    await tester.pumpAndSettle();
    expect(find.text('Your puzzle rating'), findsOneWidget);
    expect(find.text('5 of 10 solved'), findsOneWidget);
    expect(find.textContaining('finding your level'), findsNothing);
    // One point is no line.
    expect(find.byType(LineChart), findsNothing);
  });

  testWidgets('has the rating with the days below it', (tester) async {
    await tester.start();
    tester
      ..addTries(PuzzleTheme.skewer, 5, 9, daysAgo: 20)
      ..addTries(PuzzleTheme.fork, 1, 1, daysAgo: 9)
      ..addTries(PuzzleTheme.pin, 1, 2);
    await tester.openAt('/training/progress');
    expect(find.text('Your puzzle rating'), findsOneWidget);
    expect(find.text('1010'), findsWidgets);
    expect(find.text('7 of 12 solved'), findsOneWidget);
    expect(find.text('1 day in a row'), findsOneWidget);
    expect(find.text('22 December'), findsOneWidget);
    // The other is in the main navigation.
    expect(find.text('Today'), findsNWidgets(2));
    expect(find.textContaining('oldest'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Chart of your puzzle rating')), findsOneWidget);
    // It begins with the tenth puzzle. Nine days are between that and the others, and those of one day are side by side.
    final [first, second, last] = tester.places!;
    expect((first, last), (0, 1));
    expect(second, inExclusiveRange(0.9, 1));

    // A longer time ago, the year says when that was.
    tester.addTries(PuzzleTheme.fork, 1, 10, daysAgo: 400);
    await tester.pumpAndSettle();
    expect(find.text('26 November 2025'), findsOneWidget);
  });

  testWidgets('on the first day, there is one day below the chart', (tester) async {
    await tester.start();
    tester.addTries(PuzzleTheme.fork, 2, 12);
    await tester.openAt('/training/progress');
    // The other is in the main navigation.
    expect(find.text('Today'), findsNWidgets(2));
    // From the tenth puzzle on.
    expect(tester.places, hasLength(3));
    expect(tester.places!.toSet(), hasLength(3));
  });

  testWidgets('shows no more than the last two hundred puzzles', (tester) async {
    await tester.start();
    tester
      ..addTries(PuzzleTheme.fork, 5, 50, daysAgo: 3)
      ..addTries(PuzzleTheme.fork, 5, 55, daysAgo: 2)
      ..addTries(PuzzleTheme.fork, 5, 55, daysAgo: 1)
      ..addTries(PuzzleTheme.fork, 5, 55);
    await tester.openAt('/training/progress');
    expect(tester.places, hasLength(200));
    expect(find.text('20 of 215 solved'), findsOneWidget);
  });

  group('themes', () {
    testWidgets('are not judged before there are five tries', (tester) async {
      await tester.start();
      tester.addTries(PuzzleTheme.fork, 0, 4);
      await tester.openAt('/training/progress');
      expect(find.textContaining('Once you have tried five puzzles'), findsOneWidget);
      expect(find.text('Train'), findsNothing);
      expect(find.text('Going well'), findsNothing);
      await tester.tapAndSettle(find.text('All themes'));
      expect(find.text('Fewer than five tries'), findsOneWidget);
      expect(find.text('0 of 4'), findsOneWidget);
      expect(find.text('Not tried yet'), findsWidgets);
    });

    testWidgets('that go badly lead to puzzles about them', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.start();
      tester
        ..addTries(PuzzleTheme.sacrifice, 2, 6)
        ..addTries(PuzzleTheme.fork, 3, 6)
        ..addTries(PuzzleTheme.mateIn2, 4, 6)
        ..addTries(PuzzleTheme.pin, 6, 6)
        ..addTries(PuzzleTheme.opening, 5, 6);
      await tester.openAt('/training/progress');
      final names = ['Sacrifice', 'Fork', 'Mate in 2'];
      final places = [for (final name in names) tester.getTopLeft(find.text(name)).dy];
      expect(places, [...places]..sort());
      expect(find.text('Train'), findsNWidgets(3));
      expect(find.text('Pin, Opening'), findsOneWidget);

      await tester.tapAndSettle(find.bySemanticsLabel('Train: Fork'));
      expect(find.byType(ExerciseView), findsOneWidget);
      // The first is about it, and the page says so.
      expect(find.text('Fork'), findsOneWidget);
      await tester.letOtherSideMove();
      await tester.tapAndSettle(find.text('Hint'));
      while (find.text('Next puzzle').evaluate().isEmpty) {
        await tester.solve();
      }
      expect(find.textContaining(RegExp('This puzzle: .*Fork')), findsOneWidget);
      // Closing leads back to where they came from.
      await tester.tapAndSettle(find.byTooltip('Stop training'));
      expect(find.byType(ProgressScreen), findsOneWidget);
      expect(find.byType(PuzzleScreen), findsNothing);
      semantics.dispose();
    });

    testWidgets('are all on a page of their own, and each can be trained', (tester) async {
      await tester.start(screen: Screens.desktop);
      tester
        ..addTries(PuzzleTheme.fork, 3, 6)
        ..addTries(PuzzleTheme.pin, 6, 6);
      await tester.openAt('/training/progress');
      await tester.tapAndSettle(find.text('All themes'));
      expect(find.byType(ThemesScreen), findsOneWidget);
      final skewer = find.text('Skewer');
      await tester.scrollUntilVisible(skewer, 100, scrollable: find.byType(Scrollable).last);
      await tester.tapAndSettle(skewer);
      expect(find.byType(ExerciseView), findsOneWidget);
      expect(tester.widget<Text>(find.text('Skewer')).data, 'Skewer');
      await tester.openAt('/training/progress/themes');
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(find.byType(ProgressScreen), findsOneWidget);
    });

    testWidgets('that are unknown in an address lead to any puzzle', (tester) async {
      await tester.start();
      await tester.openAt('/training/progress/puzzles?theme=unheard-of');
      expect(find.byType(ExerciseView), findsOneWidget);
      expect(find.text('All themes'), findsOneWidget);
    });
  });

  testWidgets('says how much of what comes back is known', (tester) async {
    await tester.start();
    tester
      ..addTries(PuzzleTheme.fork, 1, 1)
      ..training.addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3'))
      ..training.addOpening(const OpeningLine(Side.black, 'e4 c5'))
      ..training.finishTrap(Trap.legal, isSolved: true);
    final repertoires = tester.container().read(savedRepertoiresProvider.notifier);
    for (final moves in ['1. d4 d5 2. c4 *', '1. d4 Nf6 2. Nf3 *']) {
      final repertoire = Repertoire(Side.white, readGame(moves).game);
      repertoires.add(moves, repertoire);
      for (final position in repertoire.positions) {
        tester.training.finishPosition(position, isSolved: true);
      }
    }
    final database = tester.container().read(databaseProvider)
      ..execute("UPDATE reviews SET due_at = NULL WHERE kind = 'repertoire'")
      ..execute("UPDATE reviews SET due_at = NULL WHERE item = 'black e4 c5'");
    expect(database.updatedRows, 1);
    tester.training.refresh();
    await tester.openAt('/training/progress');
    // The first move is in both of them.
    expect(tester.valueOf('Your repertoire'), '3 of 3');
    expect(tester.valueOf('Openings'), '1 of 2');
    expect(tester.valueOf('Opening traps'), '0 of 1');
    expect(find.text('Puzzle sets'), findsNothing);
  });

  testWidgets('has the own games at the end, in the order in which they were played', (
    tester,
  ) async {
    await tester.start();
    tester.addManyGames(3);
    await tester.openAt('/training/progress');
    // The user has trained nothing yet, but their games say something.
    expect(find.textContaining('It begins with your first puzzle.'), findsOneWidget);
    expect(tester.valueOf('Your mistakes'), '0 of 6');
    expect(tester.valueOf('Your accuracy in games'), endsWith('%'));
    expect(find.text('2 November 2025'), findsOneWidget);
    expect(find.text('3 December 2025'), findsOneWidget);
    await tester.tapAndSettle(find.text('Solve puzzles'));
    expect(find.byType(PuzzleScreen), findsOneWidget);
  });

  testWidgets('leaves the days out if not every game has one', (tester) async {
    await tester.start();
    tester
      ..addManyGames(1)
      ..library.setSide(tester.addOperaGame(), Side.black);
    await tester.openAt('/training/progress');
    expect(find.byType(LineChart), findsOneWidget);
    expect(tester.places, isNull);
    expect(find.textContaining('December'), findsNothing);
  });

  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    testWidgets('keeps names and numbers together on a $name', (tester) async {
      await tester.start(screen: screen);
      tester
        ..addTries(PuzzleTheme.fork, 2, 12)
        ..addSets();
      await tester.openAt('/training/progress');
      final rating = tester.getTopLeft(find.text('Your puzzle rating'));
      final worth = tester.getTopLeft(find.text('Worth practising'));
      if (screen.width > screen.height) {
        expect(worth.dx, greaterThan(rating.dx + 300));
        expect(worth.dy, lessThan(rating.dy + 50));
      } else {
        expect(worth.dy, greaterThan(rating.dy + 100));
      }
      final row = find.byType(StatisticsRow);
      await tester.scrollUntilVisible(row, 100, scrollable: find.byType(Scrollable).last);
      expect(tester.getSize(row).width, lessThan(760));
      await tester.tapAndSettle(find.byTooltip('Back to Today'));
      expect(find.byType(TrainingScreen), findsOneWidget);
    });
  }
}
