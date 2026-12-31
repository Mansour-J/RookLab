// What all pages have in common on which the user has to find a move.
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/app_shell.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/design/share_bar.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/features/board/board_screen.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/own_games_screen.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/training/training_screen.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/l10n/app_localizations_en.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';
import 'package:rooklab/training/woodpecker.dart';

import '../support/app.dart';
import '../support/every_screen.dart';
import '../support/exercises.dart';
import '../support/games.dart';
import '../support/puzzles.dart';
import '../support/spaced.dart';
import '../support/woodpecker.dart';

final _bar = find.byType(NavigationBar);
final _exercise = find.byType(ExerciseLayout);
final _wayOut = find.byIcon(Icons.close);

extension on WidgetTester {
  /// Starts the app with a game that has two mistakes of the user, and returns its identifier.
  Future<String> startWithMistakes({Size screen = Screens.phone}) async {
    await startApp(screen: screen, onBoard: false);
    final id = addOperaGame();
    library.setSide(id, Side.black);
    await pumpAndSettle();
    return id;
  }

  Finder button(String label) => find.ancestor(
    of: find.text(label),
    matching: find.byWidgetPredicate((widget) => widget is FilledButton),
  );

  Rect placeOf(String label) => getRect(button(label));

  /// Two taps in the same place, whatever is there by the second one.
  Future<void> doubleTap(String label) async {
    final at = getCenter(find.text(label));
    await tapAt(at);
    await pump(const Duration(milliseconds: 100));
    await tapAt(at);
    await pump(const Duration(milliseconds: 100));
    await pumpAndSettle();
  }
}

void main() {
  group('the bar of a phone', () {
    test('knows which pages are for exercises', () {
      for (final path in [
        ...['puzzles', 'streak', 'storm', 'today', 'games/mistakes', 'openings/repeat'],
        ...['traps/legal', 'repertoire/1/train', 'repertoire/1/lines', 'woodpecker/1/train'],
        ...['spaced/1/train', 'spaced/1/more', 'games/own/other/puzzle?id=1&show=training'],
        'games/own/players/lichess/ada/puzzle?id=1',
        'progress/puzzles?theme=fork',
      ]) {
        expect(AppShell.isForExercises('/training/$path'), isTrue, reason: path);
      }
      for (final path in [
        ...['/training', '/training/openings', '/training/traps', '/training/repertoire/1'],
        ...['/training/woodpecker', '/training/woodpecker/new', '/training/spaced/1/options'],
        ...[
          '/training/games',
          '/training/games/game/1',
          '/training/games/own/other',
          '/training/progress',
          '/training/progress/themes',
        ],
        ...['/training/games/insights/time', '/board', '/play', '/games'],
        ...['/games/other/game/1', '/books/1/1', '/settings/play'],
      ]) {
        expect(AppShell.isForExercises(path), isFalse, reason: path);
      }
    });

    testWidgets('makes place for every exercise, which always has a way out', (tester) async {
      await tester.startApp();
      var exercises = 0;
      await onEveryScreen(tester, (name) async {
        if (_exercise.evaluate().isEmpty) return;
        exercises++;
        expect(_bar, findsNothing, reason: name);
        expect(_wayOut, findsWidgets, reason: name);
      });
      expect(exercises, greaterThan(20));
    });

    testWidgets('is there before and after a training, and not at its end', (tester) async {
      await tester.startWithMistakes();
      expect(_bar, findsOneWidget);
      await tester.openAt('/training/games/mistakes');
      expect(_exercise, findsOneWidget);
      expect(_bar, findsNothing);
      for (final next in ['Next', 'Finish']) {
        await tester.pressButton('Hint');
        await tester.pressButton('Show the answer');
        await tester.pressButton(next);
      }
      // Nothing moves while the user reads how it went.
      expect(find.textContaining('You knew 0 of 2'), findsOneWidget);
      expect(_bar, findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(OwnGamesScreen), findsOneWidget);
      expect(_bar, findsOneWidget);
    });

    testWidgets('is back on the board that an exercise leads to', (tester) async {
      await tester.startWithMistakes();
      await tester.openAt('/training/puzzles');
      await tester.letOtherSideMove();
      expect(_bar, findsNothing);
      await tester.solve();
      await tester.ensureVisible(find.text('Open on the board'));
      await tester.tapAndSettle(find.text('Open on the board'));
      expect(find.byType(BoardScreen), findsOneWidget);
      expect(_bar, findsOneWidget);
    });

    testWidgets('makes place for practice in a report', (tester) async {
      final id = await tester.startWithMistakes();
      await tester.openAt(gameLocation(id));
      expect(_bar, findsOneWidget);
      await tester.tapAndSettle(find.text('Practise 2 mistakes'));
      expect(_exercise, findsOneWidget);
      expect(_bar, findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ReportScreen), findsOneWidget);
      expect(_bar, findsOneWidget);
    });

    testWidgets('does not take the second tap on the last button', (tester) async {
      final id = await tester.startWithMistakes();
      await tester.openAt(gameLocation(id));
      await tester.tapAndSettle(find.text('Practise 2 mistakes'));
      for (final next in ['Next', null]) {
        await tester.pressButton('Hint');
        await tester.pressButton('Show the answer');
        if (next != null) await tester.pressButton(next);
      }
      await tester.pump(kDoubleTapTimeout);
      await tester.doubleTap('Finish');
      expect(find.byType(ReportScreen), findsOneWidget);
      expect(_bar, findsOneWidget);
      // Soon after that, it is like any other.
      await tester.pump(kDoubleTapTimeout);
      await tester.openScreen('Today');
      expect(find.byType(TrainingScreen), findsOneWidget);
    });
  });

  testWidgets('a phone held sideways keeps its rail', (tester) async {
    await tester.startWithMistakes(screen: Screens.phoneSideways);
    await tester.openAt('/training/games/mistakes');
    expect(_exercise, findsOneWidget);
    expect(find.byType(NavigationRail), findsOneWidget);
  });

  for (final screen in [Screens.smallPhone, Screens.phone]) {
    testWidgets('the board fills a phone of $screen, and the button is at the bottom', (
      tester,
    ) async {
      await tester.startWithMistakes(screen: screen);
      await tester.openAt('/training/games/mistakes');
      final board = tester.getRect(find.byType(BoardView));
      expect((board.left, board.right), (0, screen.width));
      final question = tester.getRect(find.text('Find a better move for Black'));
      expect(question.top - board.bottom, inInclusiveRange(4, 24));
      final button = tester.placeOf('Hint');
      expect(button.width, screen.width - 32);
      expect(button.height, greaterThanOrEqualTo(48));
      expect(screen.height - button.bottom, inInclusiveRange(8, 24));
    });
  }

  group('the button', () {
    for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
      testWidgets('stays in its place on a $name', (tester) async {
        await tester.startWithMistakes(screen: screen);
        await tester.openAt('/training/games/mistakes');
        final place = tester.placeOf('Hint');
        final board = tester.getRect(find.byType(BoardView));
        await tester.pressButton('Hint');
        expect(tester.placeOf('Show the answer'), place);
        await tester.pressButton('Show the answer');
        expect(tester.placeOf('Next'), place);
        await tester.pressButton('Next');
        expect(tester.placeOf('Hint'), place);

        // The one that leads on is next to it then, and it goes where a single one would be.
        await tester.tapMoves(['b7b5']);
        expect(tester.placeOf('Try again').bottomRight, place.bottomRight);
        expect(tester.placeOf('Hint').topLeft, place.topLeft);
        expect(tester.getRect(find.byType(BoardView)), board);
      });
    }

    for (final screen in [Screens.phone, Screens.phoneSideways, Screens.tabletSideways]) {
      testWidgets('stays in its place in a set at $screen', (tester) async {
        await tester.startApp(screen: screen, onBoard: false);
        final now = tester.container().read(clockProvider)();
        final database = tester.container().read(databaseProvider);
        addSpacedSet(database, [shortPuzzle('a'), shortPuzzle('b')], id: 'set', now: now);
        final id = addSet(database, [shortPuzzle('a'), shortPuzzle('b')], now: now);
        tester.container()
          ..invalidate(spacedProvider)
          ..invalidate(woodpeckerProvider);
        for (final path in ['spaced/set', 'woodpecker/$id']) {
          await tester.openAt('/training/$path/train');
          await tester.letOtherSideMove();
          final place = tester.placeOf('Hint');
          await tester.pressButton('Hint');
          expect(tester.placeOf('Show the move'), place, reason: path);
          await tester.pressButton('Show the move');
          expect(tester.placeOf('Next puzzle'), place, reason: path);
          await tester.pressButton('Next puzzle');
          await tester.letOtherSideMove();
          expect(tester.placeOf('Hint'), place, reason: path);
        }
      });
    }

    testWidgets('does nothing at the second tap of two', (tester) async {
      await tester.startWithMistakes();
      await tester.openAt('/training/games/mistakes');
      await tester.pump(kDoubleTapTimeout);
      await tester.doubleTap('Hint');
      expect(find.text('Show the answer'), findsOneWidget);
      await tester.pump(kDoubleTapTimeout);
      await tester.doubleTap('Show the answer');
      expect(find.text('Next'), findsOneWidget);
      expect(find.text('1 of 2'), findsOneWidget);
      await tester.pump(kDoubleTapTimeout);
      await tester.doubleTap('Next');
      expect(find.text('2 of 2'), findsOneWidget);
      expect(find.text('Hint'), findsOneWidget, reason: 'nobody asked for it');
    });

    testWidgets('does not reach the page after the last one with the second tap', (tester) async {
      await tester.startApp(onBoard: false);
      addSpacedSet(
        tester.container().read(databaseProvider),
        [shortPuzzle('a'), shortPuzzle('b'), shortPuzzle('c')],
        now: DateTime.now(),
        log: {
          'a': [knew(9)],
          'b': [knew(8)],
        },
      );
      tester.container().invalidate(spacedProvider);
      await tester.openAt('/training/today');
      for (final next in ['Next', null]) {
        await tester.letOtherSideMove();
        await tester.pressButton('Hint');
        await tester.pressButton('Show the move');
        if (next != null) await tester.pressButton(next);
      }
      await tester.pump(kDoubleTapTimeout);
      final at = tester.getCenter(find.text('Finish'));
      await tester.tapAt(at);
      await tester.pump(const Duration(milliseconds: 100));
      // Whatever is there now.
      for (final button in ['Learn 1 new one', 'Enough for today']) {
        expect(find.text(button), findsOneWidget);
        expect(find.text(button).hitTestable(), findsNothing);
      }
      await tester.pump(kDoubleTapTimeout);
      expect(find.text('Enough for today').hitTestable(), findsOneWidget);
      await tester.tapAndSettle(find.text('Learn 1 new one'));
      expect(_exercise, findsOneWidget);
    });

    testWidgets('waits for the other side with what is asked of it', (tester) async {
      await tester.startApp(screen: Screens.phone, onBoard: false);
      addSet(
        tester.container().read(databaseProvider),
        [longPuzzle('a')],
        id: 'set',
        now: DateTime.now(),
      );
      tester.container().invalidate(woodpeckerProvider);
      await tester.openAt('/training/woodpecker/set/train');
      await tester.letOtherSideMove();
      await tester.tapMoves(['h2h3']);
      await tester.tap(find.text('Hint'));
      await tester.pump();
      expect(find.text('Hint'), findsOneWidget, reason: 'the other side has not moved');
      await tester.letOtherSideMove();
      expect(find.text('Show the move'), findsOneWidget);
    });

    testWidgets('is at the bottom of a panel that is too low for more', (tester) async {
      await tester.startWithMistakes(screen: const Size(720, 360));
      await tester.openAt('/training/games/mistakes');
      final place = tester.placeOf('Hint');
      expect(360 - place.bottom, lessThan(32));
      await tester.pressButton('Hint');
      await tester.pressButton('Show the answer');
      expect(tester.placeOf('Next'), place);
    });

    for (final screen in [Screens.smallPhone, Screens.phoneSideways, Screens.desktop]) {
      testWidgets('is in sight with large text, and so is the question, at $screen', (
        tester,
      ) async {
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.startWithMistakes(screen: screen);
        await tester.openAt('/training/games/mistakes');
        await tester.pump(kDoubleTapTimeout);
        expect(find.textContaining('Find a better move').hitTestable(), findsOneWidget);
        expect(find.text('Hint').hitTestable(), findsOneWidget);
        await tester.tapMoves(['g8f6']);
        await tester.pressButton('Try again');
        await tester.pressButton('Hint');
        await tester.pressButton('Show the answer');
        expect(find.text('Next').hitTestable(), findsOneWidget);
        await tester.scrollUntilVisible(
          find.text('Show it in the game'),
          100,
          scrollable: find.descendant(of: _exercise, matching: find.byType(Scrollable)).last,
        );
        expect(tester.takeException(), isNull);
      });
    }
  });

  group('after a mistake', () {
    const questions = [
      'What did it cost?',
      'What was better?',
      'Why was it wrong?',
      'What can the other side do now?',
    ];

    testWidgets('there are the answers from the report, and the way to the game', (tester) async {
      final id = await tester.startWithMistakes(screen: Screens.desktop);
      await tester.openAt('/training/games/mistakes');
      expect(find.text('In the game you played 6… ♞f6. White answered ♛b3.'), findsOneWidget);
      for (final question in questions) {
        expect(find.text(question), findsNothing);
      }
      await tester.tapMoves(['d8f6']);
      for (final question in questions) {
        expect(find.text(question), findsOneWidget);
      }
      await tester.tapAndSettle(find.text('Show it in the game'));
      expect(find.byType(ReportScreen), findsOneWidget);
      // After 6... Nf6.
      expect(tester.container().read(reportProvider(id))!.index, 12);

      // The training is as it was, and goes on.
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(find.text('6… ♛f6: That is the best move!'), findsOneWidget);
      await tester.pressButton('Next');
      expect(find.textContaining('Find a better move'), findsOneWidget);
    });

    testWidgets('the tab closes the game and its exercise together', (tester) async {
      await tester.startWithMistakes(screen: Screens.desktop);
      await tester.openAt('/training/games/mistakes');
      await tester.tapMoves(['d8f6']);
      await tester.tapAndSettle(find.text('Show it in the game'));
      await tester.tap(find.text('Today'));
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        expect(tester.takeException(), isNull);
      }
      await tester.pumpAndSettle();
      expect(find.byType(ReportScreen), findsNothing);
    });

    testWidgets('in a report, it goes back to the move there', (tester) async {
      final id = await tester.startWithMistakes(screen: Screens.desktop);
      await tester.openAt(gameLocation(id));
      await tester.tapAndSettle(find.text('Practise 2 mistakes'));
      await tester.tapMoves(['d8f6']);
      await tester.pressButton('Next');
      await tester.pressButton('Hint');
      await tester.pressButton('Show the answer');
      await tester.tapAndSettle(find.text('Show it in the game'));
      final state = tester.container().read(reportProvider(id))!;
      expect((state.isPractising, state.index), (false, 18));
    });
  });

  group('a hint', () {
    testWidgets('says nothing about costs where it has none', (tester) async {
      await tester.startWithMistakes();
      tester
          .container()
          .read(trainingProvider.notifier)
          .addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3'));
      for (final path in [
        'puzzles',
        'games/mistakes',
        'openings/repeat',
        'traps/${Trap.legal.name}',
      ]) {
        await tester.openAt('/training/$path');
        await tester.letOtherSideMove();
        expect(_exercise, findsOneWidget, reason: path);
        expect(find.text('counts as missed'), findsNothing, reason: path);
      }
    });

    testWidgets('says it in the training of the day too, for a set', (tester) async {
      await tester.startApp(onBoard: false);
      final now = tester.container().read(clockProvider)();
      addSpacedSet(
        tester.container().read(databaseProvider),
        [shortPuzzle('a')],
        id: 'set',
        now: now,
        log: {
          'a': [knew(9)],
        },
      );
      tester.container().invalidate(spacedProvider);
      await tester.openAt('/training/today');
      await tester.letOtherSideMove();
      expect(find.text('counts as missed'), findsOneWidget);
      await tester.pressButton('Hint');
      expect(find.text('Missed, because of the hint'), findsOneWidget);
      expect(find.text('It comes back tomorrow.'), findsOneWidget);
    });

    testWidgets('promises no cycle after the last one', (tester) async {
      await tester.startApp(onBoard: false);
      final id = addSet(
        tester.container().read(databaseProvider),
        [shortPuzzle('a'), shortPuzzle('b')],
        plan: (cycles: 1, goal: 50, breakDays: 1, order: CycleOrder.same),
        now: tester.container().read(clockProvider)(),
      );
      tester.container().invalidate(woodpeckerProvider);
      await tester.openAt('/training/woodpecker/$id/train');
      await tester.letOtherSideMove();
      await tester.pressButton('Hint');
      expect(find.text('Missed, because of the hint'), findsOneWidget);
      expect(find.text('It comes back in the next cycle.'), findsNothing);
    });
  });

  group('the progress', () {
    final l10n = AppLocalizationsEn();
    ExerciseProgress at(
      int number, {
      int count = 20,
      List<bool> results = const [],
      int again = 0,
      int? numberAgain,
      int later = 0,
    }) => ExerciseProgress(
      title: 'Today',
      number: number,
      count: count,
      results: results,
      again: again,
      numberAgain: numberAgain,
      later: later,
    );

    test('counts apart what comes once more', () {
      expect(at(1).label(l10n), '1 of 20');
      expect(at(1, again: 1).label(l10n), '1 of 20, and 1 again');
      expect(at(20, again: 3, numberAgain: 2).label(l10n), 'Once more: 2 of 3');
    });

    test('says how it went', () {
      expect(at(1).summary(l10n), isNull);
      expect(at(2, results: [true]).summary(l10n), '1 found');
      expect(
        at(3, results: [true, false], later: 4).summary(l10n),
        '1 found, 1 missed, 4 more later',
      );
      // Once more is not a second chance to count.
      expect(at(1, count: 1, results: [false, true], again: 1).summary(l10n), '1 missed');
      expect(at(1, count: 1, results: [false], again: 1).isOver, isFalse);
      expect(at(1, count: 1, results: [false, true], again: 1, numberAgain: 1).isOver, isTrue);
    });

    Future<void> show(WidgetTester tester, ExerciseProgress progress) => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(body: ExerciseProgressPanel(progress)),
      ),
    );

    testWidgets('has a mark for each exercise, and a sentence for screen readers', (tester) async {
      await show(tester, at(3, results: [true, false], again: 1));
      final marks = tester.widgetList<Container>(
        find.descendant(of: find.byType(ExerciseProgressPanel), matching: find.byType(Container)),
      );
      final colours = [for (final mark in marks) (mark.decoration! as BoxDecoration).color];
      expect(colours, hasLength(21));
      expect(colours.take(4).toSet(), hasLength(4), reason: 'found, missed, now and to come');
      expect(colours.skip(3).toSet(), hasLength(1));
      expect(
        find.bySemanticsLabel('Today: 3 of 20, and 1 again. 1 found, 1 missed'),
        findsOneWidget,
      );
    });

    testWidgets('fits beside the clock of a small phone', (tester) async {
      await tester.startApp(screen: Screens.smallPhone, onBoard: false);
      addSpacedSet(
        tester.container().read(databaseProvider),
        [for (var i = 0; i < 20; i++) shortPuzzle('p$i')],
        plan: const SpacedPlan(inOneGo: 20, atOnce: 50),
        id: 'set',
        now: DateTime.now(),
      );
      tester.container().invalidate(spacedProvider);
      await tester.openAt('/training/spaced/set/train');
      await tester.letOtherSideMove();
      // Ten minutes make the clock wider.
      await tester.pump(const Duration(minutes: 11));
      for (var i = 1; i <= 12; i++) {
        await tester.pressButton('Hint');
        await tester.pressButton('Show the move');
        if (i == 12) break;
        await tester.pressButton('Next puzzle');
        await tester.letOtherSideMove();
      }
      final count = find.text('12 of 20, and 12 again');
      expect(count, findsOneWidget);
      expect(tester.renderObject<RenderParagraph>(count).didExceedMaxLines, isFalse);
    });

    testWidgets('says how it went only once the last one is done', (tester) async {
      await tester.startApp(screen: Screens.phone, onBoard: false);
      addSet(
        tester.container().read(databaseProvider),
        [shortPuzzle('a')],
        id: 'set',
        now: DateTime.now(),
      );
      tester.container().invalidate(woodpeckerProvider);
      await tester.openAt('/training/woodpecker/set/train');
      await tester.letOtherSideMove();
      await tester.pressButton('Hint');
      expect(find.text('Missed, because of the hint'), findsOneWidget);
      expect(find.text('1 missed'), findsNothing);
      await tester.pressButton('Show the move');
      expect(find.text('1 missed'), findsOneWidget);
    });

    testWidgets('is one bar if there are too many for marks', (tester) async {
      await show(tester, at(2, count: 100, results: [true]));
      expect(find.byType(ShareBar), findsOneWidget);
      expect(find.bySemanticsLabel('Today: 2 of 100. 1 found'), findsOneWidget);
    });

    testWidgets('is in the panel beside the board, and in the header above it', (tester) async {
      await tester.startWithMistakes(screen: Screens.desktop);
      await tester.openAt('/training/games/mistakes');
      expect(find.byType(ExerciseProgressPanel), findsOneWidget);
      expect(find.text('1 of 2'), findsOneWidget);
      tester.resizeTo(Screens.phone);
      await tester.pumpAndSettle();
      expect(find.byType(ExerciseProgressPanel), findsNothing);
      expect(find.text('1 of 2'), findsOneWidget);
    });
  });
}
