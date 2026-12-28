import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/features/games/games_screen.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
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

  Future<void> openOwnPuzzles() async {
    await openScreen('Training');
    await ensureVisible(find.text('Puzzles from your analysed games'));
    await pumpAndSettle();
    await tapAndSettle(find.text('Puzzles from your analysed games'));
  }

  /// Goes through all games that the user wants to be searched.
  Future<void> findAll() async {
    for (var i = 0; i < 40 && engine.isSearching; i++) {
      engine.findMissedMate();
      await pumpAndSettle();
    }
  }

  List<PuzzleStatus> get statuses => [
    for (final puzzle in container().read(ownPuzzlesProvider)) puzzle.status,
  ];

  Finder get tile => find.text('Easy');
}

void main() {
  testWidgets('without analysed games, it says where to get them', (tester) async {
    await tester.startApp();
    await tester.openOwnPuzzles();
    expect(find.textContaining('missed in analysed games'), findsOneWidget);
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Games'));
    expect(find.byType(GamesScreen), findsOneWidget);
  });

  testWidgets('puzzles are found, published, and solved', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    tester.container().read(playersProvider.notifier).see(GameSite.lichess, 'ada');
    final id = tester.addMissedMate(link: _link);
    await tester.openOwnPuzzles();
    expect(find.text('ada'), findsOneWidget);
    expect(find.text('Lichess · 1 analysed game'), findsOneWidget);
    expect(find.textContaining('1 analysed game has not been searched'), findsOneWidget);

    await tester.tapAndSettle(find.text('Look for puzzles'));
    expect(find.text('Looking for puzzles: 0 of 1 game'), findsOneWidget);
    await tester.findAll();
    expect(find.textContaining('Looking for puzzles'), findsNothing);
    expect(find.text('1 to review · 0 published'), findsOneWidget);

    await tester.tapAndSettle(find.text('ada'));
    expect(find.text('Moderate (1)'), findsOneWidget);
    expect(find.textContaining('Publish those that you want to train'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^White to move, Easy, against Bob')), findsOneWidget);
    await tester.tapAndSettle(tester.tile);
    // Trying it here is no training yet.
    await tester.tapMoves(['b1b8']);
    expect(find.text('Well done!'), findsOneWidget);
    expect(find.textContaining('Played in the game: 1.'), findsOneWidget);
    expect(tester.container().read(trainingProvider).ownPuzzles, isEmpty);
    await tester.tapAndSettle(find.text('Publish'));
    expect(tester.statuses, [PuzzleStatus.published]);
    expect(find.textContaining('Nothing is waiting for a decision'), findsOneWidget);

    await tester.tapAndSettle(find.text('Published (1)'));
    expect(find.text('0 of 1 solved'), findsOneWidget);
    await tester.tapAndSettle(find.text('Solve them'));
    await tester.tapMoves(['a1a8']);
    expect(tester.container().read(trainingProvider).ownPuzzles.values, [true]);
    // The rating is for the puzzles of others.
    expect(tester.container().read(trainingProvider).puzzleRating, initialPuzzleRating);

    await tester.ensureVisible(find.text('Show it in the game'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Show it in the game'));
    expect(tester.container().read(reportProvider(id))!.game.moves.last.san, 'Kf2');
    // The puzzle is still open there.
    await tester.openScreen('Training');
    await tester.tapAndSettle(find.text('Next puzzle'));
    expect(find.text('1 of 1 solved'), findsOneWidget);
  });

  testWidgets('a wrong move counts, and the best is shown', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    tester.addMissedMate();
    await tester.openOwnPuzzles();
    await tester.tapAndSettle(find.text('Look for puzzles'));
    await tester.findAll();
    final puzzle = tester.container().read(ownPuzzlesProvider).single;
    tester.container().read(ownPuzzlesProvider.notifier).decide(puzzle, PuzzleStatus.published);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Your other games'));
    await tester.tapAndSettle(find.byTooltip('Back to the players'));
    expect(find.text('Puzzles from your analysed games'), findsWidgets);
    await tester.tapAndSettle(find.text('Your other games'));
    await tester.tapAndSettle(find.text('Solve them'));
    await tester.tapMoves(['g1f2']);
    expect(find.textContaining('That is not the move here.'), findsOneWidget);
    await tester.tapAndSettle(find.text('Show the move'));
    expect(find.textContaining('Best: 1.'), findsOneWidget);
    expect(tester.container().read(trainingProvider).ownPuzzles, {puzzle.id: false});
  });

  testWidgets('decisions have keys, can be undone, and nothing is lost', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    for (final black in ['Bob', 'Cid', 'Dan']) {
      // The same position is the same puzzle, so each is somebody else's.
      final game = missedMateGame(white: 'I against $black', black: black);
      final [(:id, isNew: _)] = tester.library.add([game]);
      tester.library
        ..setSide(id, Side.white)
        ..setAnalysis(id, game, missedMateAnalysis());
    }
    await tester.openOwnPuzzles();
    await tester.tapAndSettle(find.text('Look for puzzles'));
    await tester.findAll();
    await tester.tapAndSettle(find.text('Your other games'));
    expect(find.text('Moderate (3)'), findsOneWidget);
    await tester.tapAndSettle(tester.tile.first);
    expect(find.byTooltip('Adds the puzzle to those that you train (A)'), findsOneWidget);
    expect(find.byTooltip('Keeps the puzzle away until you restore it (R)'), findsOneWidget);
    int count(PuzzleStatus status) => tester.statuses.where((it) => it == status).length;

    await tester.pressKey(LogicalKeyboardKey.keyA);
    expect(count(PuzzleStatus.published), 1);
    await tester.pressKey(LogicalKeyboardKey.keyR);
    expect(count(PuzzleStatus.blocked), 1);
    await tester.tapAndSettle(find.byTooltip('Undo'));
    expect(count(PuzzleStatus.blocked), 0);
    await tester.pressKey(LogicalKeyboardKey.keyR);
    expect(count(PuzzleStatus.blocked), 1);
    await tester.pressKey(LogicalKeyboardKey.keyR);
    expect(count(PuzzleStatus.blocked), 2);
    // That was the last one, so the list is back.
    await tester.tapAndSettle(find.text('Undo'));
    expect(count(PuzzleStatus.blocked), 1);
    expect(find.text('Moderate (1)'), findsOneWidget);

    await tester.tapAndSettle(find.text('Show what is blocked (1)'));
    await tester.tapAndSettle(tester.tile);
    await tester.tapAndSettle(find.widgetWithText(TextButton, 'Back to review').last);
    expect(count(PuzzleStatus.ready), 2);

    await tester.tapAndSettle(find.text('Published (1)'));
    await tester.tapAndSettle(tester.tile);
    await tester.tapAndSettle(find.byTooltip('Decide about this puzzle'));
    await tester.tapAndSettle(find.text('Block'));
    expect(count(PuzzleStatus.published), 0);
    expect(find.textContaining('Nothing is published yet'), findsOneWidget);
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
      ('/training/own/other/puzzle?id=nothing', 'This puzzle is no longer there.'),
      ('/training/own/players/lichess/nobody?show=nonsense', 'Moderate (0)'),
      ('/training/own/players/nowhere/nobody', 'Moderate (0)'),
    ]) {
      tester.container().read(routerProvider).go(path);
      await tester.pumpAndSettle();
      expect(find.text(text), findsOneWidget, reason: path);
      expect(tester.takeException(), isNull);
    }
  });
}
