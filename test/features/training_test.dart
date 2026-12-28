import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_screen.dart';
import 'package:rooklab/features/games/games_screen.dart';
import 'package:rooklab/features/training/book_moves.dart';
import 'package:rooklab/features/training/openings_screen.dart';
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
import '../support/games.dart';
import '../support/texts.dart';

extension on WidgetTester {
  Future<void> openTraining(String entry) async {
    await openScreen('Training');
    await ensureVisible(find.text(entry));
    await pumpAndSettle();
    await tapAndSettle(find.text(entry));
    await letOtherSideMove();
  }

  Future<void> letOtherSideMove() async {
    await pump(const Duration(seconds: 1));
    await pumpAndSettle();
  }

  TrainingState get training => container().read(trainingProvider);

  ExerciseView get _exercise => widget(find.byType(ExerciseView));

  /// Plays all moves of the user in the exercise on the screen.
  Future<void> solve() async {
    final line = _exercise.exercise.line;
    final usersTurn = _exercise.exercise.isUsersTurn ? 0 : 1;
    for (var i = usersTurn; i < line.length; i += 2) {
      final move = line[i] as NormalMove;
      await tapMoves([NormalMove(from: move.from, to: move.to).uci]);
      if (move.promotion case final role?) {
        // The board asks what the pawn becomes, with the queen on the last rank.
        final offset = const [Role.queen, Role.knight, Role.rook, Role.bishop].indexOf(role);
        final up = move.to.rank == Rank.eighth ? -1 : 1;
        await tapAt(centerOf(Square.fromCoords(move.to.file, Rank(move.to.rank + offset * up))));
        await pumpAndSettle();
      }
      await letOtherSideMove();
    }
  }
}

void main() {
  test('every trap, theme and difficulty has words of its own', () {
    final l10n = AppLocalizationsEn();
    expectOwnTexts('trap', Trap.values, (it) => it.idea(l10n));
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

    testWidgets('a wrong move can be taken back, but counts', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.openTraining('Puzzles');
      final exercise = tester._exercise.exercise.answer();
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
      await tester.tapAndSettle(find.byTooltip('Choose a theme'));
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
    expect(find.textContaining('press “This is me”'), findsOneWidget);

    tester.library.setSide(tester.addOperaGame(), Side.black);
    await tester.openScreen('Training');
    expect(find.text('2 to repeat today'), findsOneWidget);
    await tester.openTraining('Your mistakes');
    expect(find.text('Mistake 1 of 2'), findsOneWidget);
    await tester.tapMoves(['d8f6']);
    expect(find.text('6… ♛f6: That is the best move!'), findsOneWidget);
    await tester.tapAndSettle(find.text('Next'));
    await tester.tapAndSettle(find.text('Show the answer'));
    await tester.tapAndSettle(find.text('Finish'));
    expect(find.byType(TrainingScreen), findsOneWidget);

    expect(tester.training.due(TrainingKind.mistake), isEmpty);
    expect(tester.training.reviews(TrainingKind.mistake).map((it) => it.level).toSet(), {0, 1});
    await tester.openTraining('Your mistakes');
    expect(find.text('Nothing to repeat today. Well done!'), findsOneWidget);
  });

  testWidgets('without mistakes, there is a way to the games', (tester) async {
    await tester.startApp();
    await tester.openTraining('Your mistakes');
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Games'));
    expect(find.byType(GamesScreen), findsOneWidget);
  });

  group('openings', () {
    testWidgets('the explorer says what people play, and names the opening', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.openTraining('Openings');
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
      await tester.openTraining('Openings');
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
      await tester.openTraining('Openings');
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
      await tester.openTraining('Openings');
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
      await tester.openTraining('Openings');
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
      await tester.openTraining('Openings');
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
      await tester.openTraining('Openings');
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

  testWidgets('the progress page shows what was done', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.openTraining('Progress');
    expect(find.textContaining('Solve your first puzzle'), findsOneWidget);
    final puzzle = (await tester.container().read(puzzlesProvider.future)).first;
    tester.container().read(trainingProvider.notifier)
      ..finishPuzzle(puzzle, isSolved: true)
      ..finishPuzzle(puzzle, isSolved: false);
    await tester.pumpAndSettle();
    expect(find.text('1 of 2'), findsWidgets);
    expect(find.text('Hanging piece'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Chart of your puzzle rating')), findsOneWidget);
  });

  for (final screen in [Screens.phone, Screens.desktop]) {
    testWidgets('puzzles from own games come first once there can be some, at $screen', (
      tester,
    ) async {
      await tester.startApp(screen: screen);
      await tester.openScreen('Training');
      double top(String entry) => tester.getTopLeft(find.text(entry)).dy;
      const own = 'Puzzles from your analysed games';
      expect(top(own), greaterThan(top('What your games say')));
      tester.library.setSide(tester.addOperaGame(), Side.white);
      await tester.pumpAndSettle();
      expect(top(own), lessThan(top('Puzzles')));
    });
  }

  testWidgets('is still there when the app starts again', (tester) async {
    await tester.startApp();
    final puzzle = (await tester.container().read(puzzlesProvider.future)).first;
    tester.container().read(trainingProvider.notifier).finishPuzzle(puzzle, isSolved: true);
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
    await tester.startApp();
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
    expect(find.text('Nothing to repeat today'), findsOneWidget);
    database.execute('UPDATE reviews SET due_at = 1');
    for (final state in [AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('1 to repeat today'), findsOneWidget);
  });
}
