import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_screen.dart';
import 'package:rooklab/features/games/evaluation_chart.dart';
import 'package:rooklab/features/games/explain_panel.dart';
import 'package:rooklab/features/games/games_screen.dart';
import 'package:rooklab/features/games/player_screen.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/games/review_panel.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/report_kind.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/files.dart';

import '../support/app.dart';
import '../support/downloads.dart';
import '../support/engine_options.dart';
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
    await tester.tapAndSettle(button);
    await tester.tapAndSettle(find.text('Paste'));
  }

  Future<void> openOtherGames(WidgetTester tester) async {
    await tester.openScreen('Games');
    await tester.tapAndSettle(find.textContaining('Other games').first);
  }

  Future<void> openReport(WidgetTester tester, {Size screen = Screens.phone, Side? side}) async {
    await tester.startApp(screen: screen);
    final id = tester.addOperaGame();
    if (side != null) tester.library.setSide(id, side);
    await openOtherGames(tester);
    await tester.tapAndSettle(gamesOf('Paul Morphy'));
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
      await tester.analyseEverything();
      expect(find.byType(EvaluationChart), findsOneWidget);
    });

    testWidgets('several games go into the list, each of them once', (tester) async {
      await tester.startApp();
      const games = '[White "A"]\n\n1. e4 *\n\n[White "B"]\n\n1. d4 *';
      await paste(tester, games);
      await tester.tapAndSettle(find.text('Import 2 games'));
      expect(find.text('2 games imported'), findsOneWidget);
      // They are there to see, and not only counted.
      expect(find.byType(PlayerScreen), findsOneWidget);
      expect(gamesOf('A'), findsOneWidget);
      expect(gamesOf('B'), findsOneWidget);
      expect(find.text('Not analysed'), findsNWidgets(2));
      expect(find.text('2 games not analysed'), findsOneWidget);

      await tester.tapAndSettle(find.byTooltip('Back to Games'));
      await paste(tester, '$games\n\n[White "C"]\n\n1. c4 *');
      await tester.tapAndSettle(find.text('Import 3 games'));
      expect(find.text('1 game imported. 2 were there already'), findsOneWidget);

      expect(find.text('3 games not analysed'), findsOneWidget);
      await tester.tap(find.text('Analyse'));
      await tester.pump();
      await tester.pump();
      await tester.analyseEverything();
      expect(find.textContaining('ot analysed'), findsNothing);
      expect(find.text('Analyse'), findsNothing);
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
      expect(gamesOf('Jürgen'), findsOneWidget);
      expect(gamesOf('José'), findsOneWidget);
    });
  });

  testWidgets('files that cannot be opened, and a clipboard that is in use', (tester) async {
    await tester.startApp(
      overrides: [
        choosePgnFilesProvider.overrideWithValue(() async => throw Exception('No access')),
      ],
    );
    await paste(tester, '1. e4 *');
    expect(find.text('1 game found'), findsOneWidget);
    clipboard.isInUse = true;
    await tester.tapAndSettle(find.text('Paste'));
    expect(find.text('There is no text on the clipboard.'), findsOneWidget);
    expect(find.text('1 game found'), findsNothing);
    await tester.tapAndSettle(find.text('Choose files'));
    expect(find.textContaining('No access'), findsOneWidget);
    clipboard.isInUse = false;
    await tester.tapAndSettle(find.text('Paste'));
    expect(find.textContaining('No access'), findsNothing);
    expect(find.text('1 game found'), findsOneWidget);
  });

  testWidgets('many games take a while, in which nothing else can be read', (tester) async {
    await tester.startApp();
    clipboard = FakeClipboard(tester.binding.defaultBinaryMessenger)
      ..text = [for (var i = 0; i < 2000; i++) '[White "Player $i"]\n\n1. e4 e5 2. Nf3 *']
          .join('\n\n');
    await tester.openScreen('Games');
    await tester.tapAndSettle(find.text('Import games'));
    await tester.tap(find.text('Paste'));
    await tester.pump();
    expect(find.text('Reading…'), findsOneWidget);
    expect(
      tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Choose files')).enabled,
      isFalse,
    );
    await tester.pumpAndSettle();
    for (var i = 0; i < 1000 && find.text('Reading…').evaluate().isNotEmpty; i++) {
      await tester.pump();
    }
    expect(find.text('2000 games found'), findsOneWidget);
  });

  group('the list', () {
    testWidgets('has a menu to choose games, and analyses one', (tester) async {
      await tester.startApp();
      tester.library.add([readGame('[White "A"]\n\n1. e4 *').game]);
      await openOtherGames(tester);
      await tester.chooseGames();
      await tester.tapAndSettle(gamesOf('A'));
      await tester.tap(find.widgetWithText(FilledButton, 'Analyse'));
      await tester.pump();
      await tester.pump();
      expect(engine.isSearching, isTrue);
      await tester.analyseEverything();
      expect(find.textContaining('ot analysed'), findsNothing);
    });

    testWidgets('deletes a game, and brings it back', (tester) async {
      await tester.startApp();
      tester.addOperaGame();
      await openOtherGames(tester);
      expect(find.textContaining('99% – 78%'), findsOneWidget);
      await tester.longPress(gamesOf('Paul Morphy'));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Delete'));
      expect(gamesOf('Paul Morphy'), findsNothing);
      await tester.tapAndSettle(find.text('Undo'));
      expect(gamesOf('Paul Morphy'), findsOneWidget);
      expect(find.textContaining('99% – 78%'), findsOneWidget);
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
      expect(gamesOf('Anna'), findsOneWidget);
      expect(gamesOf('Hana'), findsOneWidget);
      expect(gamesOf('Dan'), findsOneWidget);
      expect(gamesOf('Ben'), findsNothing);
      await tester.enterText(find.byType(TextField), 'nobody');
      await tester.pumpAndSettle();
      expect(find.text('No game matches.'), findsOneWidget);
    });

    testWidgets('is still there when the app starts again', (tester) async {
      await tester.startApp();
      tester.addOperaGame();
      await tester.startApp();
      await openOtherGames(tester);
      expect(gamesOf('Paul Morphy'), findsOneWidget);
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
    // Players are not kept either.
    tester.container().read(playersProvider.notifier).see(GameSite.lichess, 'Ada');
    await tester.pumpAndSettle();
    expect(find.text('Ada'), findsOneWidget);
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
      await tester.analyseEverything();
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

    testWidgets('on a phone, a line on every tab says what is wrong', (tester) async {
      await openReport(tester, side: Side.black);
      final line = find.byType(ReviewLine);
      expect(find.text('2 mistakes. Go through the moves, or tap the chart.'), findsOneWidget);
      final place = tester.getRect(line);
      expect(place.height, 48);
      expect(find.descendant(of: line, matching: find.byTooltip('Next mistake')), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Next mistake'));
      for (final tab in ['Report', 'Moves', 'Why?']) {
        await tester.chooseTab(tab);
        expect(
          find.descendant(of: line, matching: find.textContaining('6… ♞f6 is a mistake')),
          findsOneWidget,
          reason: tab,
        );
        expect(
          find.descendant(of: line, matching: find.text('Mistake 1 of 2')),
          findsOneWidget,
          reason: tab,
        );
        expect(tester.getRect(line), place, reason: 'nothing moves');
      }
      await tester.chooseTab('Report');
      // Nor for any other move.
      for (final tip in ['To the end', 'Previous move', 'Previous mistake', 'To the start']) {
        await tester.tapAndSettle(find.byTooltip(tip));
        expect(tester.getRect(line), place, reason: tip);
      }
      await tester.tapAndSettle(find.byTooltip('Next mistake'));
      await tester.tapAndSettle(
        find.descendant(of: line, matching: find.textContaining('6… ♞f6 is a mistake')),
      );
      expect(find.byType(ExplainPanel), findsOneWidget);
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
      // A finger can also go along it.
      final finger = await tester.startGesture(chart.centerLeft + const Offset(2, 0));
      await finger.moveBy(Offset(chart.width / 2, 0));
      await finger.moveTo(chart.centerRight - const Offset(1, 0));
      await finger.up();
      await tester.pumpAndSettle();
      expect(find.text('17. ♜d8# is the best move'), findsOneWidget);
    });

    testWidgets('the chart has round marks for the mistakes of White', (tester) async {
      final chart = find.descendant(
        of: find.byType(EvaluationChart),
        matching: find.byType(CustomPaint),
      );
      await openReport(tester, screen: Screens.desktop);
      // Only Black made any.
      expect(chart, isNot(paints..circle()));

      final game = readGame('[White "Ada"]\n\n1. e4 e5 2. Qh5 *').game;
      final id = tester.library.add([game]).single.id;
      tester.library.setAnalysis(
        id,
        game,
        GameAnalysis.read('{"version": 1, "depth": 9, "positions": ["20", "20", "20", "-400"]}'),
      );
      await tester.openAt('/games/$id');
      expect(chart, paints..circle());
    });

    testWidgets('leads to a key moment, to any move, and to a game from there', (tester) async {
      await openReport(tester, screen: Screens.desktop, side: Side.black);
      await tester.scrollUntilVisible(
        find.text('9… b5 is a mistake'),
        100,
        scrollable: find
            .ancestor(of: find.byType(EvaluationChart), matching: find.byType(Scrollable))
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('9… b5 is a mistake'));
      await tester.tapAndSettle(find.text('Moves'));
      expect(tester.currentMove, 'b5?');
      await tester.tapAndSettle(find.text('d6', findRichText: true));
      expect(tester.currentMove, 'd6');
      final position = tester.piecesOnBoard;

      await tester.tapAndSettle(find.byTooltip('Flip board'));
      expect(tester.orientation, Side.white);
      await tester.chooseFromMenu('Play on from here');
      // White is to move after 2… d6, and the user had Black.
      expect(find.text('The computer makes the first move.'), findsOneWidget);
      expect(tester.widget<MiniBoard>(find.byType(MiniBoard)).fen, startsWith(position));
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
      await tester.tapAndSettle(gamesOf('A'));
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
      await tester.analyseEverything();
      expect(find.byType(EvaluationChart), findsOneWidget);
    });

    testWidgets('is not made of a game with too many pieces, and the next one gets its own', (
      tester,
    ) async {
      await tester.startApp();
      final added = tester.library.add([
        readGame('[White "A"]\n[FEN "4k3/8/8/8/8/P7/PPPPPPPP/4K3 w - - 0 1"]\n\n1. b4 *').game,
        readGame('[White "B"]\n\n1. e4 *').game,
      ]);
      tester.container().read(gameAnalyserProvider.notifier).analyse([
        for (final (:id, isNew: _) in added) id,
      ]);
      await tester.pump();
      await tester.pump();
      await tester.analyseEverything();
      final state = tester.container().read(gameAnalyserProvider);
      expect(state.waiting, isEmpty);
      expect(state.failed, isNull);
      expect(
        [for (final (:id, isNew: _) in added) tester.library.row(id)!.isAnalysed],
        [false, true],
      );
      await openOtherGames(tester);
      await tester.tapAndSettle(gamesOf('A'));
      expect(find.textContaining('The engine cannot analyse that.'), findsOneWidget);
      expect(find.text('Analyse'), findsNothing);
    });
  });

  group('a report is', () {
    /// Opens the page of a game that has no report yet.
    Future<void> openNew(WidgetTester tester) async {
      await tester.startApp();
      tester.library.add([readGame('[White "A"]\n\n1. e4 *').game]);
      await openOtherGames(tester);
      await tester.tapAndSettle(gamesOf('A'));
    }

    Future<void> analyse(WidgetTester tester, String button) async {
      await tester.scrollTo(find.text(button), find.byType(Scrollable).last);
      await tester.tap(find.text(button));
      await tester.pump();
      await tester.pump();
    }

    GameAnalysis? analysis(WidgetTester tester) =>
        tester.library.read(tester.container().read(gameLibraryProvider).single.id)!.analysis;

    testWidgets('quick, until the user wants a deep one of this game', (tester) async {
      await openNew(tester);
      expect(find.text('Depth 16'), findsOneWidget);
      await analyse(tester, 'Analyse');
      expect(engine.go, 'go depth 16');
      await tester.analyseEverything();
      expect(analysis(tester)!.kind, ReportKind.quick);

      await analyse(tester, 'Make a deep report');
      expect(engine.go, 'go depth 20');
      // The quick one is still there, and above it is how far the other is.
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Cancel').hitTestable(), findsOneWidget);
      expect(find.byType(EvaluationChart), findsOneWidget);
      await tester.analyseEverything();
      expect(analysis(tester)!.kind, ReportKind.deep);
      await tester.scrollTo(find.text('Deep report · Depth 20'), find.byType(Scrollable).last);
      expect(find.text('Make a deep report'), findsNothing);

      // Another try does not make it worse.
      await tester.tapAndSettle(find.byTooltip('More'));
      await analyse(tester, 'Analyse again');
      expect(engine.go, 'go depth 20');
    });

    testWidgets('deep at once if that is what the user prefers', (tester) async {
      await openNew(tester);
      await tester.tapAndSettle(find.text('Deep'));
      expect(find.text('Depth 20'), findsOneWidget);
      await analyse(tester, 'Analyse');
      expect(engine.go, 'go depth 20');
      expect(tester.container().read(reportKindProvider), ReportKind.deep);
    });

    testWidgets('as thorough as the app may be while it saves power', (tester) async {
      await openNew(tester);
      await tester.container().read(savesPowerProvider.notifier).select(true);
      await tester.pumpAndSettle();
      expect(find.text('Depth 16, at most 5 seconds for each position'), findsOneWidget);
      await analyse(tester, 'Analyse');
      expect(engine.go, 'go depth 16 movetime 5000');
      await tester.analyseEverything();
      await tester.scrollTo(
        find.text('Quick report · Depth 16, at most 5 seconds for each position'),
        find.byType(Scrollable).last,
      );
    });

    testWidgets('not taken away from somebody who practises with it', (tester) async {
      await openReport(tester, screen: Screens.desktop, side: Side.black);
      final id = tester.container().read(gameLibraryProvider).single.id;
      tester.container().read(gameAnalyserProvider.notifier).analyse([id], kind: ReportKind.deep);
      await tester.pump();
      await tester.tapAndSettle(find.text('Practise 2 mistakes'));
      await tester.tapMoves(['d8f6']);
      expect(find.text('6… ♛f6: That is the best move!'), findsOneWidget);

      // The new report finds no mistakes at all.
      await tester.analyseEverything();
      expect(analysis(tester)!.kind, ReportKind.deep);
      expect(find.text('Mistake 1 of 2'), findsOneWidget);
      expect(find.text('6… ♛f6: That is the best move!'), findsOneWidget);
      await tester.tapAndSettle(find.text('Next'));
      await tester.tapAndSettle(find.text('Hint'));
      await tester.tapAndSettle(find.text('Show the answer'));
      await tester.tapAndSettle(find.text('Finish'));
      expect(find.text('No mistakes here. Well played!'), findsOneWidget);
    });

    testWidgets('new even if it has the same numbers as before', (tester) async {
      await openNew(tester);
      await analyse(tester, 'Analyse');
      await tester.analyseEverything();
      await analyse(tester, 'Make a deep report');
      // The answers are the same, and so is the accuracy.
      await tester.analyseEverything();
      await tester.scrollTo(find.text('Deep report · Depth 20'), find.byType(Scrollable).last);
    });
  });

  testWidgets('without Stockfish, the report says what is missing', (tester) async {
    await tester.startApp(downloads: FakeDownloads());
    tester.library.add([readGame('[White "A"]\n\n1. e4 *').game]);
    await openOtherGames(tester);
    await tester.tapAndSettle(gamesOf('A'));
    await tester.tapAndSettle(find.text('Analyse'));
    await tester.tapAndSettle(find.text('Not now'));
    expect(find.text('This needs Stockfish, which is not downloaded yet.'), findsOneWidget);
    expect(find.text('Try again'), findsNothing);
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
      await tester.tapAndSettle(find.text('Hint'));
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
        expect(engine.go, 'go depth 18 movetime 5000');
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
    await tester.analyseEverything();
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
