import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/features/games/own_games_screen.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/training/own_puzzle_screen.dart';
import 'package:rooklab/features/training/own_puzzle_words.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/own_puzzles/puzzle_finder.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';

import '../support/app.dart';
import '../support/games.dart';
import '../support/own_puzzles.dart';

const _link = 'https://lichess.org/abcdefgh';

extension on WidgetTester {
  /// Has a game in the library in which a mate was missed, by a player of Lichess if there is a [link].
  String addMissedMate({String black = 'Bob', String? link}) {
    final game = missedMateGame(black: black, link: link);
    final [(:id, isNew: _)] = library.add([game]);
    library.setAnalysis(id, game, missedMateAnalysis());
    if (link == null) library.setSide(id, Side.white);
    return id;
  }

  Future<void> openOwnPuzzles() => openAt('/training/games/own');

  /// Goes through all games that the user wants to be searched.
  Future<void> findAll() async {
    for (var i = 0; i < 40 && engine.isSearching; i++) {
      engine.findMissedMate();
      await pumpAndSettle();
    }
  }

  /// Three puzzles from the other games.
  Future<void> addThree() async {
    for (final black in ['Bob', 'Cid', 'Dan']) {
      // The same position is the same puzzle, so each is somebody else's.
      final game = missedMateGame(white: 'I against $black', black: black);
      final [(:id, isNew: _)] = library.add([game]);
      library
        ..setSide(id, Side.white)
        ..setAnalysis(id, game, missedMateAnalysis());
    }
    container().read(puzzleFinderProvider.notifier).start();
    await pumpAndSettle();
    await findAll();
    expect(statuses, hasLength(3));
  }

  List<PuzzleStatus> get statuses => [
    for (final puzzle in container().read(ownPuzzlesProvider)) puzzle.status,
  ];

  Finder get tile => find.text('Easy');
}

void main() {
  testWidgets('without analysed games, the user can say who they are', (tester) async {
    await tester.startApp();
    await tester.openOwnPuzzles();
    expect(find.textContaining('missed in analysed games'), findsOneWidget);
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Add yourself'));
    await tester.tapAndSettle(find.text('Cancel'));

    // Somebody in an analysed game may be the user. Then there can be puzzles at once.
    final game = missedMateGame();
    final [(:id, isNew: _)] = tester.library.add([game]);
    tester.library.setAnalysis(id, game, missedMateAnalysis());
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text(game.tags['White']!));
    expect(find.text('Your other games'), findsOneWidget);
    expect(find.text('Look for puzzles'), findsOneWidget);
  });

  testWidgets('puzzles are found, and solved at once', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    tester.container().read(playersProvider.notifier).see(GameSite.lichess, 'ada');
    final id = tester.addMissedMate(link: _link);
    await tester.openOwnPuzzles();
    expect(find.text('ada'), findsOneWidget);
    expect(find.text('Lichess · 1 analysed game'), findsOneWidget);
    expect(find.textContaining('1 analysed game has not been searched'), findsOneWidget);
    await tester.tapAndSettle(find.text('ada'));
    // Said once, next to the button that does it.
    expect(find.textContaining('searched'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Back to the players'));

    await tester.tapAndSettle(find.text('Look for puzzles'));
    expect(find.text('Looking for puzzles: 0 of 1 game'), findsOneWidget);
    await tester.findAll();
    expect(find.textContaining('Looking for puzzles'), findsNothing);
    expect(find.text('One puzzle, 1 to solve'), findsOneWidget);

    await tester.tapAndSettle(find.text('ada'));
    expect(find.text('Puzzles (1)'), findsOneWidget);
    expect(find.text('Left out (0)'), findsOneWidget);
    expect(find.text('0 of 1 solved'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^White to move, Easy, against Bob')), findsOneWidget);
    await tester.tapAndSettle(find.text('Solve them'));
    await tester.tapMoves(['b1b8']);
    expect(find.text('Well done!'), findsOneWidget);
    expect(find.textContaining('Played in the game: 1.'), findsOneWidget);
    // That counts, although nobody has decided about it.
    expect(tester.statuses, [PuzzleStatus.ready]);
    expect(tester.container().read(trainingProvider).ownPuzzles.values, [true]);
    // The rating is for the puzzles of others.
    expect(tester.container().read(trainingProvider).puzzleRating, initialPuzzleRating);

    await tester.ensureVisible(find.text('Show it in the game'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Show it in the game'));
    expect(tester.container().read(reportProvider(id))!.game.moves.last.san, 'Kf2');
    // The puzzle is still open below it.
    await tester.tapAndSettle(find.byTooltip('Back'));
    await tester.tapAndSettle(find.text('Next puzzle'));
    expect(find.text('1 of 1 solved'), findsOneWidget);
  });

  testWidgets('the page about the own games leads to the puzzles, and they lead back', (
    tester,
  ) async {
    await tester.startApp();
    await tester.addThree();
    await tester.openAt('/training/games');
    await tester.ensureVisible(find.text('Puzzles'));
    await tester.pumpAndSettle();
    expect(find.text('3 to solve'), findsOneWidget);
    await tester.tapAndSettle(find.text('Puzzles'));
    expect(find.text('3 puzzles, 3 to solve'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Back'));
    expect(find.byType(OwnGamesScreen), findsOneWidget);

    // What the user has left out is not to be solved any more, and what they know is not either.
    final container = tester.container();
    final puzzles = container.read(ownPuzzlesProvider);
    container.read(ownPuzzlesProvider.notifier).decide(puzzles[0], PuzzleStatus.blocked);
    container.read(trainingProvider.notifier).finishOwnPuzzle(puzzles[1].id, isSolved: true);
    await tester.pumpAndSettle();
    expect(find.text('1 to solve'), findsOneWidget);
    container.read(trainingProvider.notifier).finishOwnPuzzle(puzzles[2].id, isSolved: true);
    await tester.pumpAndSettle();
    expect(find.text('All solved'), findsOneWidget);
  });

  testWidgets('new puzzles come first, then what went wrong, and at the end what is known', (
    tester,
  ) async {
    await tester.startApp();
    await tester.addThree();
    final container = tester.container();
    final ids = [for (final puzzle in container.read(ownPuzzlesProvider)) puzzle.id];
    final training = container.read(trainingProvider.notifier);
    List<String> order() => [
      for (final puzzle
          in container
              .read(ownPuzzlesProvider)
              .toTrain(container.read(trainingProvider).ownPuzzles))
        puzzle.id,
    ];
    expect(order(), ids);
    training
      ..finishOwnPuzzle(ids[0], isSolved: true)
      ..finishOwnPuzzle(ids[1], isSolved: false);
    expect(order(), [ids[2], ids[1], ids[0]]);
    // The order stays while somebody works on it.
    await tester.openAt('/training/games/own/other');
    await tester.tapAndSettle(find.text('Solve them'));
    for (final left in [2, 1, 0]) {
      expect(find.byType(OwnPuzzleScreen), findsOneWidget, reason: '$left more');
      await tester.tapMoves(['b1b8']);
      await tester.tapAndSettle(find.text('Next puzzle'));
    }
    expect(find.text('3 of 3 solved'), findsOneWidget);
  });

  testWidgets('puzzles that an earlier version kept or left out stay so', (tester) async {
    await tester.startApp();
    await tester.addThree();
    final puzzles = tester.container().read(ownPuzzlesProvider);
    tester.container().read(ownPuzzlesProvider.notifier)
      ..decide(puzzles[0], PuzzleStatus.published)
      ..decide(puzzles[1], PuzzleStatus.blocked);
    await tester.startApp();
    // As old addresses have it.
    await tester.openAt('/training/games/own/other?show=published');
    expect(find.text('Puzzles (2)'), findsOneWidget);
    expect(find.text('Left out (1)'), findsOneWidget);
    expect(find.text('0 of 2 solved'), findsOneWidget);
  });

  testWidgets('a wrong move counts, and the best is shown', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    tester.addMissedMate();
    await tester.openOwnPuzzles();
    await tester.tapAndSettle(find.text('Look for puzzles'));
    await tester.findAll();
    final puzzle = tester.container().read(ownPuzzlesProvider).single;
    await tester.tapAndSettle(find.text('Your other games'));
    await tester.tapAndSettle(find.byTooltip('Back to the players'));
    expect(find.text('Puzzles from your games'), findsWidgets);
    await tester.tapAndSettle(find.text('Your other games'));
    await tester.tapAndSettle(find.text('Solve them'));
    await tester.tapMoves(['g1f2']);
    expect(find.textContaining('That is not the move here.'), findsOneWidget);
    await tester.tapAndSettle(find.text('Hint'));
    await tester.tapAndSettle(find.text('Show the move'));
    expect(find.textContaining('Best: 1.'), findsOneWidget);
    expect(tester.container().read(trainingProvider).ownPuzzles, {puzzle.id: false});
  });

  testWidgets('puzzles can be left out with a key, which can be undone, and nothing is lost', (
    tester,
  ) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.addThree();
    await tester.openOwnPuzzles();
    await tester.tapAndSettle(find.text('Your other games'));
    expect(find.text('Puzzles (3)'), findsOneWidget);
    await tester.tapAndSettle(tester.tile.first);
    // Nobody knows yet whether it is any good.
    expect(find.text('Leave out'), findsNothing);
    await tester.tapMoves(['b1b8']);
    expect(find.byTooltip('Hides the puzzle until you restore it (L)'), findsOneWidget);
    int count(PuzzleStatus status) => tester.statuses.where((it) => it == status).length;

    // There is nothing else to decide.
    await tester.pressKey(LogicalKeyboardKey.keyK);
    expect(count(PuzzleStatus.ready), 3);
    await tester.pressKey(LogicalKeyboardKey.keyL);
    expect(count(PuzzleStatus.blocked), 1);
    await tester.tapAndSettle(find.byTooltip('Undo'));
    expect(count(PuzzleStatus.blocked), 0);
    for (final blocked in [1, 2, 3]) {
      await tester.pressKey(LogicalKeyboardKey.keyL);
      expect(count(PuzzleStatus.blocked), blocked);
    }
    // That was the last one, so the list is back.
    expect(find.text('You have left out all of these puzzles.'), findsOneWidget);
    await tester.tapAndSettle(find.text('Undo'));
    expect(count(PuzzleStatus.blocked), 2);
    expect(find.text('Puzzles (1)'), findsOneWidget);

    await tester.tapAndSettle(find.text('Left out (2)'));
    await tester.tapAndSettle(tester.tile.first);
    // To look at it again is no training.
    final before = tester.container().read(trainingProvider).ownPuzzles;
    await tester.tapMoves(['b1b8']);
    expect(tester.container().read(trainingProvider).ownPuzzles, before);
    await tester.tapAndSettle(find.text('Restore'));
    expect(count(PuzzleStatus.ready), 2);
    await tester.tapAndSettle(find.text('Restore'));
    expect(count(PuzzleStatus.ready), 3);
    expect(find.text('Back among your puzzles'), findsOneWidget);
  }, variant: windows);

  testWidgets('the puzzles go with their game, and come back with it', (tester) async {
    await tester.startApp();
    final id = tester.addMissedMate();
    await tester.openOwnPuzzles();
    await tester.tapAndSettle(find.text('Look for puzzles'));
    await tester.findAll();
    expect(tester.statuses, hasLength(1));
    final deleted = tester.library.delete(id)!;
    await tester.pumpAndSettle();
    expect(find.textContaining('missed in analysed games'), findsOneWidget);
    tester.library.restore(deleted);
    await tester.pumpAndSettle();
    expect(tester.statuses, hasLength(1));
  });

  testWidgets('the search can be stopped, and says when it fails', (tester) async {
    await tester.startApp();
    tester.addMissedMate();
    await tester.openOwnPuzzles();
    await tester.tapAndSettle(find.text('Look for puzzles'));
    await tester.tapAndSettle(find.text('Stop'));
    expect(find.text('Look for puzzles'), findsOneWidget);
    await tester.tapAndSettle(find.text('Look for puzzles'));
    engine.die();
    await tester.pumpAndSettle();
    expect(find.textContaining('The engine stopped'), findsOneWidget);
    await tester.tapAndSettle(find.text('Try again'));
    await tester.findAll();
    expect(tester.statuses, hasLength(1));
  });

  testWidgets('addresses that lead nowhere say so', (tester) async {
    await tester.startApp();
    tester.addOperaGame();
    for (final (path, text) in [
      ('/training/games/own/other/puzzle?id=nothing', 'This puzzle is no longer there.'),
      ('/training/games/own/players/lichess/nobody?show=nonsense', 'Puzzles (0)'),
      ('/training/games/own/players/nowhere/nobody', 'Puzzles (0)'),
    ]) {
      tester.container().read(routerProvider).go(path);
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget, reason: path);
      expect(tester.takeException(), isNull);
    }
  });
}
