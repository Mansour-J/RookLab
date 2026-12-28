import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_screen.dart';
import 'package:rooklab/features/games/evaluation_chart.dart';
import 'package:rooklab/features/games/games_screen.dart';
import 'package:rooklab/features/games/player_screen.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/games/review_panel.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/notation/move_list.dart';

import '../support/app.dart';
import '../support/games.dart';

/// Stands in for the dialog of the system.
class _FakeSelector extends FileSelectorPlatform {
  List<Uint8List> files = [];

  @override
  Future<List<XFile>> openFiles({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => [for (final file in files) XFile.fromData(file)];
}

void main() {
  late FakeClipboard clipboard;

  /// Opens the Games screen, and pastes [text] into the dialog.
  Future<void> paste(WidgetTester tester, String text) async {
    clipboard = FakeClipboard(tester.binding.defaultBinaryMessenger)..text = text;
    await tester.openScreen('Games');
    final button = find.text('Import games');
    await tester.tapAndSettle(button.evaluate().isEmpty ? find.byTooltip('Import games') : button);
    await tester.tapAndSettle(find.text('Paste'));
  }

  /// Answers for every position that the analysis asks about.
  Future<void> analyseEverything(WidgetTester tester) async {
    for (var i = 0; i < 200 && engine.isSearching; i++) {
      engine
        ..report(16, ['cp 20 pv e2e4'])
        ..finish();
      await tester.pump();
      await tester.pump();
    }
    await tester.pumpAndSettle();
  }

  Future<void> openOtherGames(WidgetTester tester) async {
    await tester.openScreen('Games');
    await tester.tapAndSettle(find.byTooltip('Other games'));
  }

  Future<void> openReport(WidgetTester tester, {Size screen = Screens.phone, Side? side}) async {
    await tester.startApp(screen: screen);
    final id = tester.addOperaGame();
    if (side != null) tester.library.setSide(id, side);
    await openOtherGames(tester);
    await tester.tapAndSettle(find.text('Paul Morphy'));
  }

  group('importing', () {
    testWidgets('one game opens its report and analyses it', (tester) async {
      await tester.startApp();
      await paste(tester, '[White "Ada"]\n[Black "Bob"]\n\n1. e4 e5 *');
      expect(find.text('1 game found'), findsOneWidget);
      await tester.tap(find.text('Import 1 game'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ReportScreen), findsOneWidget);
      expect(find.text('Ada – Bob'), findsOneWidget);
      expect(find.text('Waiting for the engine'), findsOneWidget);
      await tester.pump();
      expect(engine.isSearching, isTrue);
      await analyseEverything(tester);
      expect(find.byType(EvaluationChart), findsOneWidget);
    });

    testWidgets('several games go into the list, each of them once', (tester) async {
      await tester.startApp();
      const games = '[White "A"]\n\n1. e4 *\n\n[White "B"]\n\n1. d4 *';
      await paste(tester, games);
      await tester.tapAndSettle(find.text('Import 2 games'));
      expect(find.text('2 games imported'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Other games'));
      expect(find.text('A'), findsOneWidget);
      expect(find.text('B'), findsOneWidget);
      expect(find.text('Not analysed yet'), findsNWidgets(2));

      await tester.tapAndSettle(find.byTooltip('Back to the players'));
      await paste(tester, '$games\n\n[White "C"]\n\n1. c4 *');
      await tester.tapAndSettle(find.text('Import 3 games'));
      expect(find.text('1 game imported. 2 were there already'), findsOneWidget);

      await tester.tapAndSettle(find.byTooltip('Other games'));
      await tester.tap(find.text('Analyse 3 games'));
      await tester.pump();
      await tester.pump();
      await analyseEverything(tester);
      expect(find.text('Not analysed yet'), findsNothing);
      expect(find.text('Analyse 3 games'), findsNothing);
    });

    testWidgets('tells what cannot be imported', (tester) async {
      await tester.startApp();
      await paste(
        tester,
        '1. e4 e5 2. Ke4 *\n\n[White "Empty"]\n\n*\n\n[FEN "nonsense"]\n\n1. e4 *',
      );
      expect(find.text('1 game found'), findsOneWidget);
      expect(find.textContaining('has a move that is not legal'), findsOneWidget);
      expect(find.textContaining('has no moves'), findsOneWidget);
      expect(find.textContaining('1 game cannot be read.'), findsOneWidget);

      clipboard.text = null;
      await tester.tapAndSettle(find.text('Paste'));
      expect(find.text('1 game found'), findsNothing);
      expect(tester.widget<FilledButton>(find.byType(FilledButton).last).enabled, isFalse);
    });

    testWidgets('reads files, also old ones, and does nothing if none is chosen', (tester) async {
      await tester.startApp();
      final selector = FileSelectorPlatform.instance = _FakeSelector();
      await tester.openScreen('Games');
      await tester.tapAndSettle(find.text('Import games'));
      await tester.tapAndSettle(find.text('Choose files'));
      expect(find.textContaining('found'), findsNothing);

      selector.files = [
        utf8.encode('\uFEFF[White "Jürgen"]\n\n1. e4 *'),
        latin1.encode('[White "José"]\n\n1. d4 *'),
      ];
      await tester.tapAndSettle(find.text('Choose files'));
      await tester.tapAndSettle(find.text('Import 2 games'));
      await tester.tapAndSettle(find.byTooltip('Other games'));
      expect(find.text('Jürgen'), findsOneWidget);
      expect(find.text('José'), findsOneWidget);
    });
  });

  group('the list', () {
    testWidgets('deletes a game, and brings it back', (tester) async {
      await tester.startApp();
      tester.addOperaGame();
      await openOtherGames(tester);
      expect(find.text('99%'), findsOneWidget);
      await tester.chooseFromMenu('Delete');
      expect(find.text('Paul Morphy'), findsNothing);
      await tester.tapAndSettle(find.text('Undo'));
      expect(find.text('Paul Morphy'), findsOneWidget);
      expect(find.text('99%'), findsOneWidget);
    });

    testWidgets('finds games by their players', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      tester.library.add([
        for (final name in ['Anna', 'Ben', 'Cleo', 'Dan', 'Eva', 'Finn', 'Gil', 'Hana'])
          readGame('[White "$name"]\n[Event "Cup"]\n\n1. e4 *').game,
      ]);
      await openOtherGames(tester);
      await tester.enterText(find.byType(TextField), 'cup AN');
      await tester.pumpAndSettle();
      expect(find.text('Anna'), findsOneWidget);
      expect(find.text('Hana'), findsOneWidget);
      expect(find.text('Dan'), findsOneWidget);
      expect(find.text('Ben'), findsNothing);
      await tester.enterText(find.byType(TextField), 'nobody');
      await tester.pumpAndSettle();
      expect(find.text('No game matches.'), findsOneWidget);
    });

    testWidgets('is still there when the app starts again', (tester) async {
      await tester.startApp();
      tester.addOperaGame();
      await tester.startApp();
      await openOtherGames(tester);
      expect(find.text('Paul Morphy'), findsOneWidget);
    });
  });

  testWidgets('the app starts without the games if they cannot be opened', (tester) async {
    await tester.startApp(openGames: () async => throw StateError('From a newer version'));
    expect(tester.takeException(), isStateError);
    await tester.tapMoves(['e2e4']);
    await tester.openScreen('Games');
    expect(find.textContaining('could not open your games'), findsOneWidget);
    tester.addOperaGame();
    await tester.pumpAndSettle();
    expect(find.textContaining('could not open your games'), findsOneWidget);
  });

  group('the report', () {
    testWidgets('stays while the game is analysed again', (tester) async {
      await openReport(tester);
      await tester.tapAndSettle(find.byTooltip('More'));
      await tester.tap(find.text('Analyse again'));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Analysing'), findsOneWidget);
      expect(find.byType(EvaluationChart), findsOneWidget);
      await tester.pump();
      await analyseEverything(tester);
      expect(find.textContaining('Analysing'), findsNothing);
    });

    testWidgets('leads from mistake to mistake, and says what is wrong', (tester) async {
      await openReport(tester, screen: Screens.desktop, side: Side.black);
      expect(tester.orientation, Side.black);
      await tester.tapAndSettle(find.byTooltip('Next mistake'));
      // Once in the list of key moments, and once below it.
      expect(find.text('6… ♞f6 is a mistake'), findsNWidgets(2));
      await tester.tapAndSettle(find.byTooltip('Next mistake'));
      expect(find.text('9… b5 is a mistake'), findsWidgets);
      expect(find.text('White is winning'), findsOneWidget);

      await tester.tapAndSettle(find.text('Best: ♚d8'));
      expect(find.text('This is what the engine would have played.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Moves'));
      expect(tester.currentMove, '9… ♚d8');
      await tester.tapAndSettle(find.byTooltip('Previous mistake'));
      expect(tester.currentMove, '♞f6?');
    });

    testWidgets('on a phone, it says what is wrong in the list of moves', (tester) async {
      await openReport(tester, side: Side.black);
      expect(find.text('Go through the moves, or tap the chart.'), findsNothing);
      await tester.tapAndSettle(find.text('Moves'));
      await tester.tapAndSettle(find.byTooltip('Next mistake'));
      final headline = find.text('6… ♞f6 is a mistake');
      final move = find.text('♞f6?', findRichText: true);
      expect(headline, findsOneWidget);
      expect(tester.getTopLeft(headline).dy, greaterThan(tester.getBottomLeft(move).dy));
      // All of it can be seen, wherever the move is in the list.
      for (final tip in ['Next mistake', 'To the end', 'Previous move', 'Previous mistake']) {
        await tester.tapAndSettle(find.byTooltip(tip));
        final about = tester.getRect(find.byType(ReviewPanel));
        final list = tester.getRect(find.byType(MoveList));
        expect(about.top, greaterThanOrEqualTo(list.top), reason: tip);
        expect(about.bottom, lessThanOrEqualTo(list.bottom), reason: tip);
      }
      await tester.tapAndSettle(find.byTooltip('To the start'));
      expect(find.textContaining('is a'), findsNothing);
      await tester.tapAndSettle(find.byTooltip('Next mistake'));
      await tester.tapAndSettle(find.textContaining('Best: '));
      expect(find.byType(ReviewPanel).hitTestable(), findsNothing);
    });

    testWidgets('has keys for going through the game', (tester) async {
      await openReport(tester, screen: Screens.desktop);
      await tester.tapAndSettle(find.text('Moves'));
      for (final (key, move) in [
        (LogicalKeyboardKey.arrowRight, 'e4'),
        (LogicalKeyboardKey.arrowRight, 'e5'),
        (LogicalKeyboardKey.arrowLeft, 'e4'),
        (LogicalKeyboardKey.arrowDown, '♞f6?'),
        (LogicalKeyboardKey.end, '♜d8#'),
        (LogicalKeyboardKey.arrowUp, 'b5?'),
        (LogicalKeyboardKey.home, null),
      ]) {
        await tester.pressKey(key);
        expect(tester.currentMove, move, reason: '$key');
      }
    });

    testWidgets('the chart leads to the move that is tapped', (tester) async {
      await openReport(tester, screen: Screens.desktop);
      final chart = tester.getRect(find.byType(EvaluationChart));
      await tester.tapAt(chart.centerRight - const Offset(1, 0));
      await tester.pumpAndSettle();
      expect(find.text('17. ♜d8# is the best move'), findsOneWidget);
      await tester.tapAt(chart.centerLeft + const Offset(1, 0));
      await tester.pumpAndSettle();
      expect(find.text('Go through the moves, or tap the chart.'), findsOneWidget);
    });

    testWidgets('is about the mistakes of the user, once it is known who that is', (tester) async {
      await openReport(tester, screen: Screens.desktop);
      expect(find.text('Practise 2 mistakes'), findsOneWidget);
      await tester.tapAndSettle(find.text('White').last);
      expect(find.text('No mistakes here. Well played!'), findsOneWidget);
      await tester.tapAndSettle(find.text('Black').last);
      expect(find.text('Practise 2 mistakes'), findsOneWidget);
      expect(tester.orientation, Side.black);
      expect(tester.container().read(gameLibraryProvider).single.userSide, Side.black);
    });

    testWidgets('has the mistakes to practise in sight on a phone', (tester) async {
      await openReport(tester, side: Side.black);
      final practise = tester.getRect(find.text('Practise 2 mistakes'));
      expect(practise.bottom, lessThan(tester.getRect(find.text('Accuracy')).top));
      expect(practise.bottom, lessThan(tester.getRect(find.byType(NavigationBar)).top));
    });

    testWidgets('can be cancelled, can fail, and can be tried again', (tester) async {
      await tester.startApp();
      tester.library.add([readGame('[White "A"]\n\n1. e4 *').game]);
      await openOtherGames(tester);
      await tester.tapAndSettle(find.text('A'));
      await tester.tap(find.text('Analyse'));
      await tester.pump();
      await tester.pump();
      await tester.tapAndSettle(find.text('Cancel'));
      await tester.tap(find.text('Analyse'));
      await tester.pump();
      await tester.pump();
      engine.die();
      await tester.pumpAndSettle();
      expect(find.textContaining('The engine stopped working'), findsOneWidget);
      await tester.tap(find.text('Try again'));
      await tester.pump();
      await tester.pump();
      await analyseEverything(tester);
      expect(find.byType(EvaluationChart), findsOneWidget);
    });
  });

  group('practising', () {
    Future<void> start(WidgetTester tester) async {
      await openReport(tester, screen: Screens.desktop, side: Side.black);
      await tester.tapAndSettle(find.text('Practise 2 mistakes'));
    }

    testWidgets('goes from a wrong move to the best one, and on to the end', (tester) async {
      await start(tester);
      expect(find.text('Mistake 1 of 2'), findsOneWidget);
      expect(find.text('Find a better move for Black'), findsOneWidget);

      await tester.tapMoves(['g8f6']);
      expect(find.text('6… ♞f6: That is the move from the game.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Try again'));
      await tester.tapMoves(['d8f6']);
      expect(find.text('6… ♛f6: That is the best move!'), findsOneWidget);

      await tester.tapAndSettle(find.text('Next'));
      expect(find.text('Mistake 2 of 2'), findsOneWidget);
      await tester.tapAndSettle(find.text('Show the answer'));
      expect(find.text('Best: 9… ♚d8'), findsOneWidget);
      expect(find.text('You found 1 of 2.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Finish'));
      expect(find.byType(EvaluationChart), findsOneWidget);
    });

    testWidgets('asks the engine about other moves', (tester) async {
      await start(tester);
      Future<void> attempt(String uci, String line) async {
        final move = NormalMove.fromUci(uci);
        await tester.tapAt(tester.centerOf(move.from));
        await tester.pump();
        await tester.tapAt(tester.centerOf(move.to));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.textContaining('Looking at your move'), findsOneWidget);
        expect(engine.isSearching, isTrue);
        expect(engine.go, 'go depth 18');
        engine
          ..report(18, [line])
          ..finish();
        await tester.pumpAndSettle();
      }

      await attempt('a7a6', 'cp 900 pv f3f7');
      expect(find.text('6… a6: That is not good enough.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Try again'));
      await attempt('d8d7', 'cp 160 pv b1c3');
      expect(find.text('6… ♛d7: That is a good move too.'), findsOneWidget);
      expect(find.text('Best: 6… ♛f6'), findsOneWidget);
    });

    testWidgets('going back leads to the report', (tester) async {
      await start(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(EvaluationChart), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PlayerScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(GamesScreen), findsOneWidget);
    });
  });

  testWidgets('a game goes from the board to its report, and back', (tester) async {
    await tester.startApp();
    await tester.tapMoves(['e2e4', 'e7e5']);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Analyse this game'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ReportScreen), findsOneWidget);
    await analyseEverything(tester);
    await tester.chooseFromMenu('Open on the board');
    expect(find.byType(BoardScreen), findsOneWidget);
    expect(tester.container().read(boardControllerProvider).game.toEnd().moves, hasLength(2));
  });

  testWidgets('a game that is gone', (tester) async {
    await openReport(tester);
    tester.library.delete(tester.container().read(gameLibraryProvider).single.id);
    await tester.pumpAndSettle();
    expect(find.text('This game is no longer there.'), findsOneWidget);
    await tester.tapAndSettle(find.text('Back to the games'));
    expect(find.byType(GamesScreen), findsOneWidget);
  });
}
