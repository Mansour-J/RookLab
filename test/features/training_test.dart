import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_screen.dart';
import 'package:rooklab/features/openings/book_moves.dart';
import 'package:rooklab/features/openings/openings_screen.dart';
import 'package:rooklab/features/training/own_puzzle_words.dart';
import 'package:rooklab/features/training/training_screen.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations_en.dart';
import 'package:rooklab/own_puzzles/own_puzzle.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';

import '../support/app.dart';
import '../support/exercises.dart';
import '../support/games.dart';
import '../support/puzzles.dart';
import '../support/texts.dart';

/// As wide as a phone, and high enough to see everything at once.
const _highPhone = Size(412, 1400);

extension on WidgetTester {
  Future<void> openTraining(String entry) async {
    await openScreen('Training');
    // What is further down is not there before somebody scrolls. A group can have the same name as its first entry.
    if (find.text(entry).evaluate().isEmpty) {
      await scrollUntilVisible(find.text(entry), 200, scrollable: find.byType(Scrollable).last);
    }
    await ensureVisible(find.text(entry).last);
    await pumpAndSettle();
    await tapAndSettle(find.text(entry).last);
    await letOtherSideMove();
  }

  TrainingState get training => container().read(trainingProvider);
}

void main() {
  test('every trap, theme and difficulty has words of its own', () {
    final l10n = AppLocalizationsEn();
    expectOwnTexts('trap', Trap.values, (it) => it.idea(l10n));
    expectOwnTexts('shortTrap', Trap.values, (it) => it.shortIdea(l10n));
    expectOwnTexts('theme', PuzzleTheme.values, (it) => it.label(l10n));
    expect(PuzzleDifficulty.values.map((it) => it.label(l10n)), ['Easy', 'Medium', 'Hard']);
  });

  group('puzzles', () {
    testWidgets('that cannot be read say so', (tester) async {
      await tester.startApp(
        overrides: [
          puzzleSourceProvider.overrideWithValue(
            PuzzlesInMemory(() async => throw const FormatException('Damaged')),
          ),
        ],
      );
      await tester.openTraining('Puzzles');
      expect(tester.takeException(), isFormatException);
      expect(find.text('The puzzles could not be read.'), findsOneWidget);
    });

    testWidgets('can be left', (tester) async {
      await tester.startApp();
      await tester.openTraining('Puzzles');
      await tester.tapAndSettle(find.byTooltip('Stop training'));
      expect(find.byType(TrainingScreen), findsOneWidget);
    });

    testWidgets('are solved one after the other, and change the rating', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.openTraining('Puzzles');
      for (var i = 1; i <= 5; i++) {
        final id = tester.widget(find.byType(ExerciseView)).key;
        await tester.solve();
        expect(find.text('Well done!'), findsOneWidget);
        expect(find.textContaining('This puzzle:'), findsOneWidget);
        expect(tester.training.puzzles, hasLength(i));
        await tester.tapAndSettle(find.text('Next puzzle'));
        await tester.letOtherSideMove();
        expect(tester.widget(find.byType(ExerciseView)).key, isNot(id));
      }
      expect(tester.training.puzzleRating, greaterThan(initialPuzzleRating + 100));
    });

    testWidgets('have a rating once the level of the user is known', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      final puzzles = await tester.container().read(puzzlesProvider.future);
      final training = tester.container().read(trainingProvider.notifier);
      const finding = 'RookLab is still finding your level. Your rating comes after';
      Finder rating() => find.textContaining(RegExp('[Rr]ating:? [0-9]'));

      await tester.openTraining('Puzzles');
      expect(find.text('$finding 10 more puzzles.'), findsOneWidget);
      while (find.text('Next puzzle').evaluate().isEmpty) {
        await tester.tapAndSettle(find.text('Hint'));
        await tester.tapAndSettle(find.text('Show the move'));
        await tester.letOtherSideMove();
      }
      expect(find.text('$finding 9 more puzzles.'), findsOneWidget);
      expect(rating(), findsNothing);

      for (final puzzle in puzzles.take(8)) {
        training.finishPuzzle(puzzle, isSolved: false);
      }
      await tester.tapAndSettle(find.text('Next puzzle'));
      await tester.letOtherSideMove();
      expect(find.text('$finding one more puzzle.'), findsOneWidget);
      await tester.solve();
      final first = tester.training.puzzleRating;
      expect(find.text('RookLab has found your level. Your rating: $first'), findsOneWidget);

      await tester.tapAndSettle(find.text('Next puzzle'));
      await tester.letOtherSideMove();
      expect(
        find.textContaining('Your rating: $first. A hint leaves it as it is.'),
        findsOneWidget,
      );
      await tester.solve();
      final now = tester.training.puzzleRating;
      expect(find.text('Your rating: $now (+${now - first})'), findsOneWidget);
    });

    testWidgets('go on by themselves if the user wants that, and stay there', (tester) async {
      await tester.startApp(
        overrides: [
          puzzleSourceProvider.overrideWithValue(
            PuzzlesInMemory(() async => [for (var i = 0; i < 9; i++) shortPuzzle('$i')]),
          ),
        ],
      );
      await tester.openTraining('Puzzles');
      Key? puzzle() => tester.widget(find.byType(ExerciseView, skipOffstage: false)).key;
      Future<void> solve() async {
        await tester.letOtherSideMove();
        await tester.tapMoves(['d1d8']);
        expect(find.text('Well done!'), findsOneWidget);
      }

      Future<void> wait() async {
        await tester.pump(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      }

      var before = puzzle();
      await solve();
      await wait();
      expect(puzzle(), before, reason: 'only if the user wants that');
      await tester.tapAndSettle(find.byTooltip('Choose a theme'));
      await tester.tapAndSettle(find.text('Go on by itself after a solved puzzle'));
      await tester.tapAndSettle(find.text('All themes').last);
      expect(puzzle(), isNot(before));

      before = puzzle();
      await solve();
      expect(puzzle(), before);
      await wait();
      expect(puzzle(), isNot(before));

      // Whoever goes on doing something with the puzzle finds it again.
      for (final (name, comeBack) in [
        ('Open on the board', () => tester.openAt('/training/puzzles')),
        ('All themes', () => tester.sendKeyEvent(LogicalKeyboardKey.escape)),
      ]) {
        before = puzzle();
        await solve();
        await tester.tapAndSettle(find.text(name));
        await wait();
        await comeBack();
        await tester.pumpAndSettle();
        expect(puzzle(), before, reason: name);
        await tester.tapAndSettle(find.text('Next puzzle'));
        expect(puzzle(), isNot(before), reason: name);
      }
    });

    testWidgets('a wrong move can be taken back, but counts', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.openTraining('Puzzles');
      final exercise = tester.exercise.answer();
      final wrong = [
        for (final MapEntry(key: from, value: targets) in exercise.game.position.legalMoves.entries)
          for (final to in targets.squares)
            if (NormalMove(from: from, to: to) case final move
                when !exercise.game.position.board.pawns.has(from) &&
                    exercise.attempt(move).wrong != null)
              move,
      ].first;
      await tester.tapMoves([wrong.uci]);
      expect(find.textContaining('That is not the move here.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Try again'));
      await tester.solve();
      expect(find.textContaining('That is how it goes.'), findsOneWidget);
      expect(tester.training.puzzles.single.isSolved, isFalse);
      expect(tester.training.puzzleRating, lessThan(initialPuzzleRating));
    });

    testWidgets('can be about one theme', (tester) async {
      await tester.startApp();
      await tester.openTraining('Puzzles');
      await tester.tapAndSettle(find.text('All themes'));
      await tester.tapAndSettle(find.text('Mate in 1'));
      await tester.letOtherSideMove();
      expect(find.text('Mate in 1'), findsOneWidget);
      await tester.solve();
      expect(find.textContaining('Mate in 1'), findsNWidgets(2));
      await tester.tapAndSettle(find.text('Open on the board'));
      expect(find.byType(BoardScreen), findsOneWidget);
      expect(tester.piecesOnBoard, isNotEmpty);
    });
  });

  testWidgets('own mistakes come back until they are known', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.openTraining('Your mistakes');
    expect(find.textContaining('Your mistakes come from your own games'), findsOneWidget);

    tester.library.setSide(tester.addOperaGame(), Side.black);
    await tester.openScreen('Training');
    // All that is due, and the entry about these.
    expect(find.text('2 to repeat today'), findsNWidgets(2));
    expect(find.text('2 mistakes'), findsOneWidget);
    await tester.openTraining('Your mistakes');
    expect(find.text('Mistake 1 of 2'), findsOneWidget);
    await tester.tapMoves(['d8f6']);
    expect(find.text('6… ♛f6: That is the best move!'), findsOneWidget);
    await tester.tapAndSettle(find.text('Next'));
    await tester.tapAndSettle(find.text('Hint'));
    await tester.tapAndSettle(find.text('Show the answer'));
    await tester.tapAndSettle(find.text('Finish'));
    expect(find.byType(TrainingScreen), findsOneWidget);

    expect(tester.training.due(TrainingKind.mistake), isEmpty);
    expect(tester.training.reviews(TrainingKind.mistake).map((it) => it.level).toSet(), {0, 1});
    await tester.openTraining('Your mistakes');
    expect(find.text('Nothing to repeat today. Well done!'), findsOneWidget);
  });

  testWidgets('without games, the page about mistakes asks for a player', (tester) async {
    await tester.startApp();
    await tester.openTraining('Your mistakes');
    await tester.tapAndSettle(find.text('Add yourself'));
    expect(find.text('Whose games are these?'), findsNothing, reason: 'that is known here');
    expect(find.widgetWithText(FilledButton, 'Add'), findsOneWidget);
  });

  group('openings', () {
    testWidgets('the explorer says what people play, and names the opening', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.openTraining('Opening explorer');
      expect(find.text('Starting position'), findsOneWidget);
      await tester.tapAndSettle(find.text('e4'));
      expect(find.text('B00'), findsOneWidget);
      await tester.tapMoves(['c7c5']);
      expect(find.text('Sicilian Defense'), findsOneWidget);
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(find.text('Sicilian Defense'), findsNothing);
    });

    testWidgets('the explorer goes through a line, and leads to the board and back', (
      tester,
    ) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.openTraining('Opening explorer');
      await tester.tapMoves(['e2e4', 'c7c5']);
      await tester.tapAndSettle(find.byTooltip('To the start'));
      expect(find.text('Starting position'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Next move'));
      await tester.tapAndSettle(find.byTooltip('Next move'));
      expect(find.text('Sicilian Defense'), findsOneWidget);
      // A screen reader has the whole row as one button.
      tester.semantics.tap(find.semantics.byLabel(RegExp('^knight f3, ')));
      await tester.pumpAndSettle();
      expect(tester.container().read(explorerProvider).game.moves.last.san, 'Nf3');

      await tester.tapAndSettle(find.byTooltip('Flip board'));
      expect(tester.orientation, Side.black);
      await tester.chooseFromMenu('Open on the board');
      expect(find.byType(BoardScreen), findsOneWidget);
      expect(tester.orientation, Side.black);
      expect(tester.container().read(boardControllerProvider).game.moves, hasLength(3));
      await tester.openAt('/training/openings');
      await tester.tapAndSettle(find.byTooltip('Back to the training'));
      expect(find.byType(TrainingScreen), findsOneWidget);
    });

    testWidgets('the explorer says where the book ends', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.openTraining('Opening explorer');
      await tester.tapMoves(['a2a4', 'h7h5', 'h2h4', 'a7a5', 'a1a3', 'h8h6']);
      expect(find.text('The book ends here.'), findsOneWidget);
    });

    testWidgets('are repeated one after the other', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      tester.container().read(trainingProvider.notifier)
        ..addOpening(const OpeningLine(Side.white, 'e4'))
        ..addOpening(const OpeningLine(Side.white, 'd4'));
      await tester.openAt('/training/openings/repeat');
      for (final (number, next) in [(1, 'Next'), (2, 'Finish')]) {
        expect(find.text('$number of 2'), findsOneWidget);
        // Each is new, so it is shown first.
        expect(find.text('Play the moves that the arrow shows'), findsOneWidget);
        await tester.solve();
        await tester.tapAndSettle(find.text('Now without help'));
        await tester.solve();
        await tester.tapAndSettle(find.text(next));
      }
      expect(find.byType(OpeningsScreen), findsOneWidget);
      expect(tester.training.due(TrainingKind.opening), isEmpty);
    });

    testWidgets('that are learnt lead to their position, and say when they are known', (
      tester,
    ) async {
      await tester.startApp(screen: Screens.desktop);
      tester
          .container()
          .read(trainingProvider.notifier)
          .addOpening(const OpeningLine(Side.black, 'e4 c5'));
      database.execute('UPDATE reviews SET due_at = NULL');
      await tester.startApp(screen: Screens.desktop);
      await tester.openTraining('Opening explorer');
      await tester.scrollUntilVisible(
        find.text('As Black, known'),
        200,
        scrollable: find
            .ancestor(of: find.byType(BookMoves), matching: find.byType(Scrollable))
            .first,
      );
      await tester.tapAndSettle(find.text('Sicilian Defense'));
      expect(tester.orientation, Side.black);
      expect(tester.piecesOnBoard, contains('2p5'));
    });

    testWidgets('can be found by their name', (tester) async {
      await tester.startApp();
      await tester.openTraining('Opening explorer');
      await tester.tapAndSettle(find.byTooltip('Search for an opening'));
      await tester.enterText(find.byType(TextField), 'nonsense');
      await tester.pumpAndSettle();
      expect(find.text('No opening has that name.'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'evans gambit accepted');
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Italian Game: Evans Gambit Accepted').first);
      expect(find.text('Italian Game: Evans Gambit Accepted'), findsOneWidget);
    });

    testWidgets('can be learnt without looking for it in a menu', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.startApp();
      await tester.openTraining('Opening explorer');
      // Nothing was played yet.
      expect(find.text('Learn it as'), findsNothing);
      await tester.tapMoves(['e2e4']);
      FilledButton button(String side) => tester.widget(find.widgetWithText(FilledButton, side));
      expect(button('White').enabled, isTrue);
      expect(button('Black').enabled, isFalse);
      await tester.tapMoves(['c7c5']);
      expect(find.bySemanticsLabel('Learn it as Black'), findsOneWidget);
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Black'));
      expect(find.text('Added to the openings that you are learning'), findsOneWidget);
      expect(tester.training.reviews(TrainingKind.opening).single.item, 'black e4 c5');
      semantics.dispose();
    });

    testWidgets('can be learnt, repeated, and forgotten again', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.openTraining('Opening explorer');
      tester
          .container()
          .read(explorerProvider.notifier)
          .open(Opening.gameOf('e4 e5 Nf3 Nc6 Bb5 a6'));
      await tester.pumpAndSettle();
      await tester.chooseFromMenu('Learn it as Black');
      await tester.ensureVisible(find.textContaining('Repeat (1)'));
      await tester.tapAndSettle(find.textContaining('Repeat (1)'));
      await tester.letOtherSideMove();
      expect(tester.orientation, Side.black);
      // The first time, the moves are shown.
      expect(find.text('Play the moves that the arrow shows'), findsOneWidget);
      await tester.solve();
      expect(tester.training.attempts, isEmpty);
      await tester.tapAndSettle(find.text('Now without help'));
      await tester.letOtherSideMove();
      expect(find.text('Play the opening'), findsOneWidget);
      await tester.solve();
      expect(find.text('Well done!'), findsOneWidget);
      expect(tester.training.reviews(TrainingKind.opening).single.level, 1);
      await tester.tapAndSettle(find.text('Finish'));
      final remove = find.byTooltip('Stop learning this line');
      await tester.ensureVisible(remove);
      await tester.pumpAndSettle();
      final before = tester.training.reviews(TrainingKind.opening);
      await tester.tapAndSettle(remove);
      expect(tester.training.reviews(TrainingKind.opening), isEmpty);
      // With what was learnt.
      await tester.tapAndSettle(find.text('Undo'));
      expect(tester.training.reviews(TrainingKind.opening), before);
      expect(remove, findsOneWidget);
    });
  });

  testWidgets('a trap is set, explained, and marked as learnt', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.openTraining('Opening traps');
    expect(find.text('None learnt yet'), findsOneWidget);
    expect(find.text('Philidor Defence · Mate without the queen'), findsOneWidget);
    // Its name says which opening it is.
    expect(find.text('A knight gives mate on move 6'), findsOneWidget);
    await tester.tapAndSettle(find.text('Légal’s Mate'));
    await tester.solve();
    await tester.tapAndSettle(find.text('Now without help'));
    await tester.solve();
    expect(find.text('Well done!'), findsOneWidget);
    expect(find.textContaining('Whoever takes it is mated'), findsOneWidget);
    await tester.tapAndSettle(find.text('Next trap'));
    expect(find.text('Fried Liver Attack'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Stop training'));
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    expect(find.text('1 of 22 learnt'), findsOneWidget);
    await tester.openScreen('Training');
    expect(find.text('1 of 22 learnt'), findsOneWidget);
  });

  testWidgets('the last trap leads back to the list', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.openAt('/training/traps/${Trap.values.last.name}');
    await tester.letOtherSideMove();
    await tester.solve();
    await tester.tapAndSettle(find.text('Now without help'));
    await tester.letOtherSideMove();
    await tester.solve();
    await tester.tapAndSettle(find.text('Finish'));
    expect(find.text('Légal’s Mate'), findsOneWidget);
  });

  testWidgets('has three groups below what is due today', (tester) async {
    for (final screen in [_highPhone, Screens.desktop]) {
      await tester.startApp(screen: screen, onBoard: false);
      final headings = [
        for (final name in ['Puzzles', 'Your games', 'Openings'])
          tester.getTopLeft(find.text(name).first),
      ];
      final today = tester.getBottomLeft(find.text('Solve puzzles')).dy;
      expect(headings.map((it) => it.dy), everyElement(greaterThan(today)));
      // Side by side where there is room.
      expect({for (final it in headings) it.dy}, hasLength(screen == _highPhone ? 3 : 1));
      expect({for (final it in headings) it.dx}, hasLength(screen == _highPhone ? 1 : 3));
    }
  });

  testWidgets('is still there when the app starts again', (tester) async {
    await tester.startApp();
    final puzzle = (await tester.container().read(puzzlesProvider.future)).first;
    final training = tester.container().read(trainingProvider.notifier)
      ..finishPuzzle(puzzle, isSolved: true);
    await tester.openScreen('Training');
    expect(find.text('Finding your level'), findsOneWidget);
    for (var i = 1; i < settlingPuzzles; i++) {
      training.finishPuzzle(puzzle, isSolved: i.isEven);
    }
    final rating = tester.training.puzzleRating;
    await tester.startApp();
    await tester.openScreen('Training');
    expect(find.text('Rating $rating'), findsOneWidget);
  });

  testWidgets('an address of a trap that does not exist leads to the list', (tester) async {
    await tester.startApp();
    tester.container().read(routerProvider).go('/training/traps/nothing');
    await tester.pumpAndSettle();
    expect(find.text('Légal’s Mate'), findsOneWidget);
  });

  testWidgets('sees that a new day has begun when the app comes back', (tester) async {
    await tester.startApp(screen: _highPhone);
    await tester.openScreen('Training');
    tester
        .container()
        .read(trainingProvider.notifier)
        .addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3'));
    final tomorrow = DateTime.now().add(const Duration(days: 1)).millisecondsSinceEpoch;
    database.execute('UPDATE reviews SET due_at = ?', [tomorrow]);
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('Nothing to repeat today'), findsWidgets);
    expect(find.text('1 to repeat today'), findsNothing);
    database.execute('UPDATE reviews SET due_at = 1');
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('1 to repeat today'), findsNWidgets(2));
  });
}
