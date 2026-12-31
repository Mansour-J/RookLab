// One training for all that is due today.
import 'package:dartchess/dartchess.dart' show NormalMove, Side;
import 'package:flutter/widgets.dart' show Size;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/training_screen.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';

import '../support/app.dart';
import '../support/exercises.dart';
import '../support/games.dart';
import '../support/own_puzzles.dart';

extension on WidgetTester {
  Training get training => container().read(trainingProvider.notifier);
  List<Due> get due => container().read(dueProvider);

  /// The user has seen each of its positions once, and should repeat them now.
  String addRepertoire(String name, String moves) {
    final repertoire = Repertoire(Side.white, readGame(moves).game);
    final id = container().read(savedRepertoiresProvider.notifier).add(name, repertoire);
    for (final position in repertoire.positions) {
      training.finishPosition(position, isSolved: true);
    }
    repeatAll();
    return id;
  }

  /// Lets some days pass.
  void repeatAll() {
    database.execute('UPDATE reviews SET due_at = 1');
    training.refresh();
  }

  /// An opening, a position and a trap, and two mistakes, which are not trained with the others.
  void addSomeOfEach() {
    library.setSide(addOperaGame(), Side.black);
    training
      ..addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3'))
      ..finishTrap(Trap.legal, isSolved: true);
    addRepertoire('Queen’s pawn', '1. d4 *');
  }

  /// Gives up on what is on the page.
  Future<void> giveUp() async {
    await pressButton('Hint');
    await pressButton(
      find.text('Show the answer').evaluate().isEmpty ? 'Show the move' : 'Show the answer',
    );
    await letOtherSideMove();
  }

  /// Checks where the user is, and what the exercise is about.
  void expectAt(String number, String kind) {
    expect(find.text(number), findsOneWidget);
    expect(find.text(kind), findsOneWidget);
  }
}

void main() {
  testWidgets('goes through everything, whatever kind it is', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    tester.addSomeOfEach();
    await tester.pumpAndSettle();
    expect(find.text('1 opening, 1 position, 1 trap'), findsOneWidget);
    expect(find.text('3 to repeat'), findsOneWidget);
    await tester.tapAndSettle(find.text('Start'));

    // An opening that is new is shown first. That is one of the three and not two.
    tester.expectAt('1 of 3', 'Openings');
    // In the main navigation, and above how far the user is.
    expect(find.text('Today'), findsNWidgets(2));
    if (find.text('Play the moves that the arrow shows').evaluate().isNotEmpty) {
      await tester.solve();
      await tester.tapAndSettle(find.text('Now without help'));
      tester.expectAt('1 of 3', 'Openings');
    }
    await tester.solve();
    await tester.tapAndSettle(find.text('Next'));

    tester.expectAt('2 of 3', 'Your repertoire');
    expect(find.text('1 found'), findsOneWidget);
    await tester.giveUp();
    await tester.tapAndSettle(find.text('Next'));

    tester.expectAt('3 of 3', 'Opening traps');
    expect(find.text('1 found, 1 missed'), findsOneWidget);
    await tester.letOtherSideMove();
    await tester.solve();
    await tester.tapAndSettle(find.text('Finish'));
    expect(find.text('Everything is repeated'), findsOneWidget);
    // The one that they did not know, and those that they have only just learned.
    expect(find.text('You knew 2 of 3 at once. 2 come back tomorrow.'), findsOneWidget);
    expect(find.text('Enough for today'), findsNothing);
    expect(tester.due, everyElement(isA<DueMistake>()));
    await tester.pressButton('Finish');
    expect(find.byType(TrainingScreen), findsOneWidget);
    expect(find.text('Solve puzzles'), findsOneWidget);
    // The page does not say that nothing is left, right above the mistakes.
    expect(find.text('Nothing to repeat from sets or openings'), findsOneWidget);
    expect(find.text('2 mistakes to repeat'), findsOneWidget);
  });

  testWidgets('with nothing to do, there are puzzles', (tester) async {
    await tester.startApp(onBoard: false);
    tester.addOperaGame();
    await tester.pumpAndSettle();
    expect(find.text('Start'), findsNothing);
    expect(find.text('Nothing to repeat today'), findsOneWidget);
    await tester.tapAndSettle(find.text('Solve puzzles'));
    expect(find.byType(ExerciseView), findsOneWidget);
    await tester.openAt('/training/today');
    expect(find.text('Nothing to repeat today. Well done!'), findsOneWidget);
    await tester.tapAndSettle(find.text('Solve puzzles'));
    expect(find.byType(ExerciseView), findsOneWidget);
  });

  testWidgets('stops after twenty, and asks whether to go on', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    tester.addManyGames(13);
    await tester.openAt('/training/games/mistakes');
    for (var i = 1; i <= 20; i++) {
      tester.expectAt('$i of 20', 'Your mistakes');
      await tester.giveUp();
      await tester.tapAndSettle(find.text(i == 20 ? 'Finish' : 'Next'));
    }
    expect(find.text('20 repeated'), findsOneWidget);
    expect(find.text('You knew 0 of 20 at once. 20 come back tomorrow.'), findsOneWidget);
    expect(find.text('Enough for today'), findsOneWidget);
    await tester.pressButton('6 more');
    tester.expectAt('1 of 6', 'Your mistakes');
  });

  testWidgets('the mistakes alone also go on after twenty', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    tester.addManyGames(11);
    await tester.openAt('/training/mistakes');
    for (var i = 1; i <= 20; i++) {
      expect(find.text('$i of 20'), findsOneWidget);
      expect(find.textContaining('2 more later'), findsOneWidget);
      await tester.giveUp();
      await tester.tapAndSettle(find.text(i == 20 ? '2 more' : 'Next'));
    }
    expect(find.text('1 of 2'), findsOneWidget);
    expect(find.textContaining('more later'), findsNothing);
  });

  testWidgets('can be left at any time, and the rest stays', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    tester.addRepertoire('Two answers', '1. d4 d5 2. c4 *');
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Start'));
    tester.expectAt('1 of 2', 'Your repertoire');
    await tester.tapMoves(['d2d4']);
    await tester.tapAndSettle(find.byTooltip('Stop training'));
    expect(find.text('1 position'), findsOneWidget);
    await tester.tapAndSettle(find.text('Start'));
    tester.expectAt('1 of 1', 'Your repertoire');
  });

  testWidgets('what is gone in the meantime is left out', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    final first = tester.addOperaGame();
    tester.library.setSide(first, Side.black);
    tester.addManyGames(1);
    await tester.openAt('/training/games/mistakes');
    tester.expectAt('1 of 4', 'Your mistakes');
    await tester.giveUp();
    // The game with the second mistake.
    tester.library.delete(first);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Next'));
    tester.expectAt('2 of 3', 'Your mistakes');
  });

  testWidgets('a position in two repertoires is there once, and gone with them', (tester) async {
    await tester.startApp(onBoard: false);
    final first = tester.addRepertoire('Queen’s pawn', '1. d4 *');
    final second = tester.addRepertoire('Slow', '1. d4 d5 2. Nf3 *');
    await tester.pumpAndSettle();
    expect(tester.due, hasLength(2));
    expect(find.text('2 positions'), findsOneWidget);
    final repertoires = tester.container().read(savedRepertoiresProvider.notifier)..delete(first);
    await tester.pumpAndSettle();
    expect(tester.due, hasLength(2));
    repertoires.delete(second);
    await tester.pumpAndSettle();
    expect(tester.due, isEmpty);
    expect(find.textContaining(RegExp(r'^\d+ to repeat')), findsNothing);
    // Nothing else was done here, so this is like the first start.
    expect(find.text('Nothing to repeat today'), findsOneWidget);
  });

  testWidgets('traps that are due are on the page before theirs', (tester) async {
    // High enough to see everything at once.
    await tester.startApp(screen: const Size(412, 1400), onBoard: false);
    tester.training.finishTrap(Trap.legal, isSolved: true);
    await tester.pumpAndSettle();
    expect(find.text('1 of 22 learnt'), findsOneWidget);
    tester.repeatAll();
    await tester.pumpAndSettle();
    expect(find.text('1 trap'), findsOneWidget);
    expect(find.text('1 to repeat'), findsNWidgets(2));
  });

  group('a hint', () {
    testWidgets('names the piece, and then shows the move', (tester) async {
      await tester.startApp(screen: Screens.desktop, onBoard: false);
      TrainingState state() => tester.container().read(trainingProvider);
      tester.training.addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3 Nc6 Bb5 a6 O-O'));
      // They have seen it before, and knew it.
      final before = state().reviews(TrainingKind.opening).single;
      tester.training.finishReview(TrainingKind.opening, before, isSolved: true);
      tester.repeatAll();
      await tester.openAt('/training/openings/repeat');
      await tester.tapMoves(['e2e4']);
      await tester.letOtherSideMove();
      // At a later move, and only for that one.
      await tester.tapAndSettle(find.text('Hint'));
      expect(find.textContaining('knight on g1'), findsOneWidget);
      expect(find.text('Show the move'), findsOneWidget);
      await tester.tapMoves(['g1f3']);
      await tester.letOtherSideMove();
      expect(find.text('Hint'), findsOneWidget);
      await tester.tapMoves(['f1b5']);
      await tester.letOtherSideMove();
      // Castling is a move of the king.
      await tester.tapAndSettle(find.text('Hint'));
      expect(find.textContaining('king on e1'), findsOneWidget);
      await tester.tapMoves(['e1g1']);
      expect(find.text('Found, with a hint. It comes back tomorrow.'), findsOneWidget);

      final review = state().reviews(TrainingKind.opening).single;
      expect(review.level, 0);
      final days = review.dueAt!.difference(DateTime.now());
      expect(days, lessThan(const Duration(days: 1)));
      expect(tester.due, isEmpty);
    });

    testWidgets('leaves the rating as it is, and seeing the move does not', (tester) async {
      await tester.startApp(screen: Screens.desktop, onBoard: false);
      TrainingState state() => tester.container().read(trainingProvider);
      // The page only speaks of the rating once it fits the user.
      final puzzles = await tester.container().read(puzzlesProvider.future);
      for (final puzzle in puzzles.take(settlingPuzzles)) {
        tester.training.finishPuzzle(puzzle, isSolved: true);
      }
      final before = state().puzzleRating;
      await tester.openAt('/training/puzzles');
      await tester.letOtherSideMove();
      expect(find.textContaining('A hint leaves it as it is.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Hint'));
      await tester.solve();
      expect(find.text('Found, with a hint.'), findsOneWidget);
      expect(state().puzzleRating, before);
      expect(find.text('Rating $before (stays the same)'), findsOneWidget);
      expect(state().puzzles.last.isSolved, isFalse);

      await tester.tapAndSettle(find.text('Next puzzle'));
      await tester.letOtherSideMove();
      while (find.text('Next puzzle').evaluate().isEmpty) {
        await tester.giveUp();
      }
      expect(state().puzzleRating, lessThan(before));
      // It is not offered again, so nothing says that it comes back.
      expect(find.text('That is how it goes.'), findsOneWidget);
    });

    testWidgets('after a wrong move takes that back', (tester) async {
      await tester.startApp(screen: Screens.desktop, onBoard: false);
      await tester.addOwnPuzzles(1);
      await tester.openAt('/training/own/other/puzzle?id=0');
      final exercise = tester.exercise;
      final wrong = [
        for (final MapEntry(key: from, value: targets) in exercise.game.position.legalMoves.entries)
          for (final to in targets.squares)
            if (exercise.attempt(NormalMove(from: from, to: to)).wrong != null)
              if (!exercise.game.position.board.pawns.has(from)) NormalMove(from: from, to: to),
      ].first;
      await tester.tapMoves([wrong.uci]);
      expect(find.textContaining('That is not the move here.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Hint'));
      expect(find.textContaining('That is not the move here.'), findsNothing);
      expect(find.textContaining('Look at'), findsOneWidget);
    });

    testWidgets('is not there in Streak and Storm', (tester) async {
      await tester.startApp(screen: Screens.desktop, onBoard: false);
      for (final kind in ['streak', 'storm']) {
        await tester.openAt('/training/$kind');
        await tester.letOtherSideMove();
        expect(find.text('Hint'), findsNothing, reason: kind);
      }
    });
  });
}
