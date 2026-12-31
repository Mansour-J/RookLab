// What comes after all that is due today, and what the card on the training page says about it beforehand.
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/exercises/practice_view.dart';
import 'package:rooklab/features/training/today_card.dart';
import 'package:rooklab/features/training/today_screen.dart';
import 'package:rooklab/features/training/training_screen.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

import '../support/app.dart';
import '../support/contrast.dart';
import '../support/exercises.dart';
import '../support/games.dart';
import '../support/puzzles.dart';
import '../support/roles.dart';
import '../support/spaced.dart';
import '../support/woodpecker.dart';

final _now = DateTime(2026, 12, 31, 12);

/// All of them are solved by d1d8.
List<Puzzle> _some(String name, int count) => [
  for (var i = 0; i < count; i++) shortPuzzle('$name$i'),
];

extension on WidgetTester {
  Future<void> start({Size screen = Screens.phone}) => startApp(
    screen: screen,
    onBoard: false,
    overrides: [clockProvider.overrideWithValue(() => _now)],
  );

  /// Adds a set of six with this [name], of which so many are due.
  void addSpaced(String name, {int due = 0, SpacedPlan plan = const SpacedPlan()}) {
    addSpacedSet(
      container().read(databaseProvider),
      _some(name, 6),
      name: name,
      plan: plan,
      log: {
        for (var i = 0; i < due; i++) '$name$i': [knew(9)],
      },
      now: _now,
      id: name,
    );
    container().invalidate(spacedProvider);
  }

  /// Adds a set of four with this [name], of which two are done in the third cycle.
  void addWoodpecker(String name, {List<List<Went>>? cycles}) {
    addSet(
      container().read(databaseProvider),
      _some(name, 4),
      name: name,
      cycles:
          cycles ??
          [
            [60, 60, 60, 60],
            [30, 30, 240, 480],
            [9, 9, null, null],
          ],
      now: _now,
      id: name,
    );
    container().invalidate(woodpeckerProvider);
  }

  Future<void> tapButton(String text) async {
    await ensureVisible(find.text(text));
    await pressButton(text);
    await letOtherSideMove();
  }

  /// Does so many puzzles, all but the first [missed] at once.
  Future<void> doPuzzles(int count, {int missed = 0}) async {
    for (var i = 1; i <= count; i++) {
      if (i <= missed) {
        await tapMoves(['d1d7']);
        await tapAndSettle(find.text('Try again'));
      }
      await solve();
      await tapButton(i == count ? 'Finish' : 'Next');
    }
  }
}

void main() {
  testWidgets('leads on to the new puzzles, and then to the cycle', (tester) async {
    await tester.start();
    tester
      ..addSpaced('Mixed', due: 2, plan: const SpacedPlan(inOneGo: 5, atOnce: 10))
      ..addWoodpecker('Forks and pins');
    await tester.openAt('/training/today');
    await tester.letOtherSideMove();
    expect(find.text('1 of 2 · Spaced repetition'), findsOneWidget);
    await tester.doPuzzles(2, missed: 1);

    expect(find.text('Everything is repeated'), findsOneWidget);
    expect(find.text('You knew 1 of 2 at once. 1 comes back tomorrow.'), findsOneWidget);
    expect(find.text('There is more, if you want'), findsOneWidget);
    // Four are new, and three of them belong to today.
    expect(find.text('3 new puzzles'), findsOneWidget);
    expect(find.text('Mixed, spaced repetition'), findsOneWidget);
    expect(find.text('Forks and pins, cycle 3'), findsOneWidget);
    expect(find.text('2 of 4 done. The other 2 took 12 min in cycle 2.'), findsOneWidget);
    expect(find.text('Enough for today'), findsOneWidget);

    await tester.tapButton('Learn 3 new ones');
    expect(find.text('1 of 3 · Spaced repetition'), findsOneWidget);
    expect(find.text('You have not seen this one yet.'), findsOneWidget);
    await tester.doPuzzles(3, missed: 1);
    expect(find.text('3 new puzzles done'), findsOneWidget);
    // Whoever sees a puzzle for the first time sees it again soon.
    expect(find.textContaining('You solved 2 of 3 at once.'), findsOneWidget);
    expect(find.textContaining('tomorrow'), findsOneWidget);
    expect(find.textContaining('Learn '), findsNothing);

    await tester.tapButton('Go on');
    expect(find.text('3 of 4 · Cycle 3'), findsOneWidget);
  });

  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('can always be left, on a $name with text of size $scale', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.start(screen: screen);
        tester
          ..addSpaced('Mixed', due: 1)
          ..addWoodpecker('Forks and pins');
        await tester.openAt('/training/today');
        await tester.letOtherSideMove();
        await tester.doPuzzles(1);
        expect(find.text('Everything is repeated'), findsOneWidget);
        final enough = find.text('Enough for today');
        expect(enough.hitTestable(), findsOneWidget);
        // What else there is can be reached too.
        final goOn = find.text('Go on');
        await tester.ensureVisible(goOn);
        await tester.pumpAndSettle();
        expect(goOn.hitTestable(), findsOneWidget);
        expect(enough.hitTestable(), findsOneWidget);
        // Beside each other only where there is room for both.
        expect(
          tester.getTopLeft(goOn).dy < tester.getTopLeft(enough).dy ||
              tester.getTopLeft(goOn).dx > tester.getTopRight(enough).dx,
          isTrue,
        );
        expect(
          tester.getTopLeft(goOn).dx > tester.getTopRight(enough).dx,
          screen.width > screen.height && scale == 1,
        );
        await tester.tapAndSettle(enough);
        expect(find.byType(TrainingScreen), findsOneWidget);
      });
    }
  }

  testWidgets('has the new puzzles of one set after the other', (tester) async {
    await tester.start(screen: Screens.desktop);
    const plan = SpacedPlan(inOneGo: 1, atOnce: 5);
    tester
      ..addSpaced('Untouched', plan: plan)
      ..addSpaced('Begun', due: 1, plan: plan);
    await tester.openAt('/training/today');
    await tester.letOtherSideMove();
    await tester.doPuzzles(1);
    // The one that was begun has no room for more today.
    expect(find.text('Untouched, spaced repetition'), findsOneWidget);
    expect(find.text('Begun, spaced repetition'), findsNothing);
    await tester.tapButton('Learn 1 new one');
    await tester.doPuzzles(1);
    expect(find.text('1 new puzzle done'), findsOneWidget);
    expect(find.text('There is more, if you want'), findsNothing);
    await tester.pressButton('Finish');
    expect(find.byType(TrainingScreen), findsOneWidget);
  });

  testWidgets('offers nothing new before everything is repeated', (tester) async {
    await tester.start(screen: Screens.desktop);
    for (final name in ['a', 'b', 'c', 'd']) {
      tester.addSpaced(name, due: 6);
    }
    tester.addSpaced('new');
    await tester.openAt('/training/today');
    await tester.letOtherSideMove();
    await tester.doPuzzles(20);
    expect(find.text('20 repeated'), findsOneWidget);
    expect(find.text('4 more'), findsOneWidget);
    expect(find.text('There is more, if you want'), findsNothing);
    await tester.tapButton('4 more');
    await tester.doPuzzles(4);
    expect(find.text('Everything is repeated'), findsOneWidget);
    expect(find.text('Learn 6 new ones'), findsOneWidget);
  });

  testWidgets('with nothing to repeat, Start begins with the new puzzles', (tester) async {
    await tester.start(screen: Screens.desktop);
    tester
      ..addSpaced('Mixed')
      ..addWoodpecker('Forks and pins');
    await tester.openAt('/training');
    expect(find.text('6 new puzzles'), findsOneWidget);
    expect(find.text('Mixed, spaced repetition'), findsOneWidget);
    expect(
      find.textContaining('Then Forks and pins, cycle 3, if you want', findRichText: true),
      findsOneWidget,
    );
    await tester.tapButton('Start');
    expect(find.text('1 of 6'), findsOneWidget);
    expect(find.text('You have not seen this one yet.'), findsOneWidget);
    expect(find.byType(ExerciseView), findsOneWidget);
    await tester.solve();
    // What is gone in the meantime is not asked any more.
    tester.container().read(spacedProvider.notifier).delete('Mixed');
    await tester.tapButton('Next');
    expect(find.text('1 new puzzle done'), findsOneWidget);
    expect(find.text('Forks and pins, cycle 3'), findsOneWidget);
  });

  testWidgets('with only a cycle, Start goes on with it', (tester) async {
    await tester.start(screen: Screens.desktop);
    tester.addWoodpecker('Forks and pins');
    await tester.openAt('/training');
    final card = find.byType(TodayCard);
    expect(
      find.descendant(of: card, matching: find.text('Forks and pins, cycle 3')),
      findsOneWidget,
    );
    expect(find.descendant(of: card, matching: find.text('2 of 4 done')), findsOneWidget);
    // Its clock would not count the time that somebody looks at a board here.
    expect(find.descendant(of: card, matching: find.byType(MiniBoard)), findsNothing);
    await tester.tapButton('Start');
    expect(find.text('3 of 4'), findsOneWidget);
    expect(find.text('Cycle 3'), findsOneWidget);

    await tester.openAt('/training/today');
    expect(find.text('Nothing to repeat today'), findsOneWidget);
    expect(find.textContaining('You knew'), findsNothing);
    await tester.tapButton('Go on');
    expect(find.text('3 of 4'), findsOneWidget);
    expect(find.text('Cycle 3'), findsOneWidget);
  });

  testWidgets('says nothing about time if nobody can know it', (tester) async {
    await tester.start(screen: Screens.desktop);
    tester.addWoodpecker(
      'First',
      cycles: [
        [9, null, null, null],
      ],
    );
    await tester.openAt('/training/today');
    expect(find.text('1 of 4 done.'), findsOneWidget);
  });

  for (final (screen, size) in [(Screens.phone, 88.0), (Screens.desktop, 144.0)]) {
    testWidgets('the card shows the question of what comes first, $size wide', (tester) async {
      await tester.start(screen: screen);
      tester.addSpaced('Mixed', due: 2);
      await tester.openAt('/training');
      // The card and the row of the sets say the same.
      expect(find.text('2 to repeat'), findsOneWidget);
      expect(find.text('2 to repeat, 4 new'), findsOneWidget);
      expect(
        find.textContaining('Then 4 new ones, if you want', findRichText: true),
        findsOneWidget,
      );
      final board = tester.widget<MiniBoard>(
        find.descendant(of: find.byType(TodayCard), matching: find.byType(MiniBoard)),
      );
      // After the first move of the other side, and before the answer.
      expect(board.fen, startsWith('6k1/5ppp/8/8/8/8/1r3PPP/3R2K1 w'));
      expect((board.lastMove!.uci, board.orientation), ('a2b2', Side.white));
      expect(board.size, size);
    });
  }

  group('a page about a part of it', () {
    Future<void> open(WidgetTester tester, DuePart part) async {
      await tester.start(screen: Screens.desktop);
      tester.library.setSide(tester.addOperaGame(), Side.black);
      tester
          .container()
          .read(trainingProvider.notifier)
          .addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3'));
      tester.addSpaced('Mixed');
      await tester.openAt('/training');
      final navigator = Navigator.of(tester.element(find.byType(TrainingScreen)));
      final page = TodayScreen(part: part, parent: '/games/other');
      navigator.push(MaterialPageRoute<void>(builder: (_) => page)).ignore();
      await tester.pumpAndSettle();
    }

    testWidgets('can leave the mistakes out', (tester) async {
      await open(tester, DuePart.withoutMistakes);
      expect(find.text('1 of 1'), findsOneWidget);
      expect(find.text('Openings'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Stop training'));
      expect(find.byType(TodayScreen), findsNothing);
      expect(find.byType(TrainingScreen), findsNothing);
    });

    testWidgets('can have nothing but the mistakes', (tester) async {
      await open(tester, DuePart.mistakes);
      for (final number in [1, 2]) {
        expect(find.text('$number of 2'), findsOneWidget);
        expect(find.text('Your mistakes'), findsOneWidget);
        expect(find.byType(PracticeView), findsOneWidget);
        await tester.pressButton('Hint');
        await tester.pressButton(
          find.text('Show the answer').evaluate().isEmpty ? 'Show the move' : 'Show the answer',
        );
        await tester.tapAndSettle(find.text(number == 1 ? 'Next' : 'Finish'));
      }
      expect(find.text('Your mistakes'), findsOneWidget);
      expect(find.text('Everything is repeated'), findsOneWidget);
      // There are new puzzles, but they have nothing to do with the games.
      expect(find.text('There is more, if you want'), findsNothing);
      await tester.pressButton('Finish');
      expect(find.byType(TodayScreen), findsNothing);
    });
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('can be read and tapped by everybody, ${theme.name}', (tester) async {
      final semantics = tester.ensureSemantics();
      storePreferences({PreferenceKey.themeMode.storageKey: theme.name});
      await tester.start();
      tester
        ..addSpaced('Mixed', due: 1)
        ..addWoodpecker('Forks and pins');
      Future<void> check(String page) async {
        await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: page);
        await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: page);
        await expectEnoughContrast(tester, reason: page);
        expect(tappableWithoutRole(tester), isEmpty, reason: page);
      }

      await tester.openAt('/training');
      await check('the card');
      await tester.openAt('/training/today');
      await tester.letOtherSideMove();
      await tester.doPuzzles(1);
      expect(find.text('Go on'), findsOneWidget);
      await check('the end');
      semantics.dispose();
    });
  }

  testWidgets('a screen reader hears how it went, and what each button is for', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.start();
    tester.addSpaced('Mixed', due: 1);
    await tester.openAt('/training/today');
    await tester.letOtherSideMove();
    await tester.doPuzzles(1);
    expect(
      tester.getSemantics(find.text('Everything is repeated')),
      isSemantics(label: 'Everything is repeated', isHeader: true, isLiveRegion: true),
    );
    expect(find.bySemanticsLabel('5 new puzzles\nMixed, spaced repetition'), findsOneWidget);
    expect(
      tester.getSemantics(find.widgetWithText(FilledButton, 'Learn 5 new ones')),
      isSemantics(label: 'Learn 5 new ones', isButton: true),
    );
    semantics.dispose();
  });
}
