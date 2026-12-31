// Renders the app at the sizes it is designed for, to look at.
//
//     flutter test tool/screenshots_test.dart
//
// The pictures go to build/screenshots. This is a test only because that is the way to render an
// app without a device. It checks nothing, so it is not in the test folder.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' show CommentShapeColor, NormalMove, Side, Square;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart'
    show
        ChoiceChip,
        PageStorageKey,
        ListView,
        CustomScrollView,
        FilledButton,
        ListTile,
        OutlinedButton,
        Scaffold,
        Scrollable,
        Tab;
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_design.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/design/app_colors.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/tablebases.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/books/reader_controller.dart';
import 'package:rooklab/features/games/game_card.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/openings/openings_screen.dart';
import 'package:rooklab/features/openings/repertoire_screen.dart';
import 'package:rooklab/features/play/bot_match.dart';
import 'package:rooklab/features/play/bots_setup.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/game_switches.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/people_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_setup.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/features/play/player_names.dart';
import 'package:rooklab/features/play/turning.dart';
import 'package:rooklab/features/settings/board_gallery.dart';
import 'package:rooklab/features/settings/engine_options.dart';
import 'package:rooklab/features/settings/settings_part.dart';
import 'package:rooklab/features/settings/theme_mode.dart';
import 'package:rooklab/features/training/storm_controller.dart';
import 'package:rooklab/features/training/streak_controller.dart';
import 'package:rooklab/library/bot_records.dart';
import 'package:rooklab/library/find_games.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/opening_loader.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/bot_game_table.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';

import '../test/flutter_test_config.dart';
import '../test/support/app.dart';
import '../test/support/books.dart';
import '../test/support/chess.dart';
import '../test/support/engine_options.dart';
import '../test/support/every_screen.dart';
import '../test/support/games.dart';
import '../test/support/puzzles.dart';
import '../test/support/web.dart';

/// Morphy's opera game, with notes to show what the move list can do.
const _operaGame = r'''
[Event "A night at the opera"]
[Date "1858.??.??"]
[White "Paul Morphy"]
[Black "Duke Karl / Count Isouard"]
[Result "1-0"]

1. e4 e5 2. Nf3 d6 3. d4 Bg4?! {This gives up the bishop for a knight.} (3... exd4 4. Nxd4 (4. Qxd4 Nc6 5. Bb5) 4... Nf6 $14) 4. dxe5 Bxf3 5. Qxf3 dxe5 6. Bc4 Nf6 7. Qb3 Qe7 8. Nc3 (8. Qxb7 {wins a pawn} Qb4+ {but the queens come off.}) 8... c6 9. Bg5 b5? 10. Nxb5! cxb5 11. Bxb5+ Nbd7 12. O-O-O Rd8 13. Rxd7 Rxd7 14. Rd1 Qe6 15. Bxd7+ Nxd7 16. Qb8+!! Nxb8 17. Rd8# 1-0
''';

/// There is something of almost every kind to mark in it.
final _positionForMarks = gameFrom(
  'r2qr1k1/p4ppp/2n2n2/2pp2B1/1b2n3/2NP1N2/PPP1QPPP/R4K1R b - - 0 1',
);

/// What Stockfish 19 says about the pictured positions, at depth 22.
const _spanishLines = [
  'cp -23 pv g8f6 e1h1 f6e4 f1e1 e4d6 f3e5 f8e7 b5f1 c6e5 e1e5 e8h8 d2d4 e7f6 e5e1 d6f5 d4d5',
  'cp -28 pv a7a6 b5a4 g8f6 e1h1 f6e4 d2d4 b7b5 a4b3 d7d5 d4e5 c8e6 b1d2 e4c5 c2c3 f8e7 b3c2',
  'cp -29 pv f8e7 e1h1 a7a6 b5a4 g8f6 f1e1 b7b5 a4b3 e8h8 c2c3 d7d5 e4d5 f6d5 f3e5 c6e5 e1e5',
];
const _operaLines = [
  'cp -318 pv c7c6 c1g5 e8d8 e1a1 d8c7 c4f7 b8d7 a2a4 a7a5 c1b1 h7h6 g5h4 g7g5 h4g3 d7c5 b3c4',
  'cp -393 pv e7b4 c4f7 e8d8 b3e6 b4e7 e6c4 c7c6 e1h1 b8d7 a2a3 d7b6 c4a2 d8c7 b2b4 a8d8 a1b1',
  'cp -449 pv b8d7 b3b7 e7d8 c1e3 a8b8 b7c6 f8b4 e3a7 b8a8 a7e3 b4c3 b2c3 e8h8 f2f3 d7b6 c4b3',
];

/// Short, but they look like games.
const _otherGames = [
  '[White "You"]\n[Black "Maia 1500"]\n[Result "0-1"]\n[Date "2025.12.20"]\n[TimeControl "600"]\n\n'
      '1. e4 e5 2. Nf3 Nc6 3. Bc4 Nd4 4. Nxe5 Qg5 5. Nxf7 Qxg2 6. Rf1 Qxe4+ 7. Be2 Nf3# 0-1',
  '[White "Capablanca"]\n[Black "You"]\n[Result "1/2-1/2"]\n[Site "https://lichess.org/abcd1234"]\n'
      '[Date "2025.12.18"]\n[TimeControl "180+2"]\n\n'
      '1. d4 Nf6 2. c4 e6 3. Nc3 Bb4 4. Qc2 O-O 5. a3 Bxc3+ 6. Qxc3 b6 7. Bg5 Bb7 1/2-1/2',
];

const _onlineGames = [
  ('rookie', 'knightowl', 'white', '180+2', '1. e4 e5 2. Qh5 Nc6 3. Bc4 Nf6 4. Qxf7#'),
  (
    'passedpawn',
    'rookie',
    'white',
    '600+0',
    '1. d4 d5 2. Bf4 Nf6 3. e3 c5 4. c3 Nc6 5. Nd2 e6 6. Ngf3 Bd6 7. Bg3 O-O',
  ),
  ('rookie', 'endgamer', null, '60+0', '1. c4 e5 2. Nc3 Nf6 3. g3 d5 4. cxd5 Nxd5 5. Bg2 Nb6'),
  ('fianchetto', 'rookie', 'black', '900+10', '1. f3 e5 2. g4 Qh4#'),
  ('rookie', 'tempo', 'black', '180+2', '1. e4 c5 2. Nf3 d6 3. d4 cxd4 4. Nxd4 Nf6 5. Nc3 a6'),
];

void main() {
  setUpAll(() => testExecutable(() {}));

  for (final MapEntry(key: name, value: size) in Screens.all.entries) {
    for (final theme in ['light', 'dark']) {
      testWidgets('$name, $theme', (tester) async {
        // Tests draw shadows as black outlines unless told otherwise.
        debugDisableShadows = false;
        if (size == Screens.desktop) debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        storePreferences({PreferenceKey.themeMode.storageKey: theme});
        await tester.startApp(screen: size);
        final prefix = '${name.replaceAll(' ', '-')}-$theme';

        await _save(tester, '$prefix-new');
        await tester.tapMoves(['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5']);
        Future<void> saveWithEngine(String name, List<String> lines) async {
          await tester.tapAndSettle(_engineSwitch);
          engine
            ..report(22, lines)
            ..finish();
          await tester.pumpAndSettle();
          await _save(tester, name);
          await tester.tapAndSettle(_engineSwitch);
        }

        await saveWithEngine('$prefix-engine', _spanishLines);
        await tester.tapAt(tester.centerOf(Square.d7));
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-board');

        final game = readGame(_operaGame).game.toEnd();
        await tester.show(game.goTo(game.moves[14]));
        await _save(tester, '$prefix-game');
        await saveWithEngine('$prefix-game-engine', _operaLines);
        await tester.show(game);
        await _save(tester, '$prefix-mate');

        final tools = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
        await tools.read(threatIsShownProvider.notifier).select(true);
        await tester.show(game.goTo(game.moves[13]));
        engine
          ..report(14, ['cp -300 pv e7b4'])
          ..finish();
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-threat');
        await tools.read(threatIsShownProvider.notifier).select(false);
        final board = tools.read(boardControllerProvider.notifier);
        board
          ..draw(Square.b3, Square.f7)
          ..take(CommentShapeColor.red)
          ..draw(Square.f7, Square.f7)
          ..annotate(note: 'Both pieces look at f7.', glyphs: [5]);
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-drawing');
        board.take(null);
        await tester.chooseFromMenu('Write a note');
        await _save(tester, '$prefix-note');
        await tester.tapAndSettle(find.text('Cancel'));
        tools.read(routerProvider).go('/board/editor');
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-editor');
        tools.read(routerProvider).go('/board');
        await tester.pumpAndSettle();

        await tester.openScreen('Play');
        await _save(tester, '$prefix-play-setup');
        await tester.scrollUntilVisible(
          find.text('Other clock'),
          200,
          scrollable: _choicesOf<PlaySetup>(),
        );
        await tester.pumpAndSettle();
        await tester.tapAndSettle(find.text('Other clock'));
        await _save(tester, '$prefix-play-clock');
        await tester.tapAndSettle(find.text('Cancel'));
        await tester.openAt('/play/options');
        await _save(tester, '$prefix-play-options');
        await tester.openScreen('Play');
        final play =
            ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
                .read(playProvider.notifier)
              ..start(
                const GameSetup(
                  opponent: MaiaOpponent(1500),
                  side: Side.white,
                  timeControl: TimeControl(10, 0),
                ),
                userName: 'You',
              );
        await tester.pumpAndSettle();
        maia.moves.addAll(['e7e5', 'b8c6', 'c6d4', 'd8g5']);
        Future<void> moveInGame(
          String move, {
          required String best,
          String scores = '30 -30',
          String answer = 'a7a6',
        }) async {
          final [before, after] = scores.split(' ');
          engine
            ..report(14, ['cp $before pv $best'])
            ..finish(best);
          await tester.pumpAndSettle();
          await tester.tapMoves([move]);
          if (move != best) {
            engine
              ..report(14, ['cp $after pv $answer'])
              ..finish(answer);
          }
          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
        }

        // The scores are those of Stockfish at depth 20.
        await moveInGame('e2e4', best: 'e2e4');
        await moveInGame('g1f3', best: 'g1f3');
        await moveInGame('f1c4', best: 'f1b5', scores: '18 14');
        await _save(tester, '$prefix-play');
        await moveInGame('f3e5', best: 'f3d4', scores: '129 54', answer: 'd8g5');
        await _save(tester, '$prefix-play-pause');
        await tester.tapAndSettle(find.byTooltip('Show the best move'));
        await _save(tester, '$prefix-play-pause-best');
        await tester.tapAndSettle(find.byTooltip('Play on'));
        await tester.pump(const Duration(seconds: 1));
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-play-mistake');
        final settings = [
          explainMovesProvider,
          judgeOpponentProvider,
          playEvaluationBarProvider,
          playEvaluationNumberProvider,
        ];
        for (final setting in settings) {
          await tools.read(setting.notifier).select(true);
        }
        engine
          ..report(14, ['cp -54 pv c4f7'])
          ..finish('c4f7');
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-play-coach');
        await tester.openAt('/play/options');
        await _save(tester, '$prefix-play-options-all');
        await tester.openScreen('Play');
        for (final setting in settings) {
          await tools.read(setting.notifier).select(false);
        }
        await tester.pumpAndSettle();
        if (find.widgetWithText(Tab, 'Moves').evaluate().isNotEmpty) {
          await tester.chooseTab('Moves');
          await _save(tester, '$prefix-play-moves');
          await tester.chooseTab('Game');
        }
        await tools.read(premovesProvider.notifier).select(true);
        await tester.tapMoves(['e5f7', 'f7h8']);
        await _save(tester, '$prefix-play-planned');
        play.resign();
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-play-over');
        play.close();
        final records = tools.read(botRecordsProvider.notifier);
        for (final (number, outcome) in [
          for (var win = 0; win < 3; win++) BotGameOutcome.won,
          BotGameOutcome.drawn,
          BotGameOutcome.lost,
        ].indexed) {
          records
            ..add('comet $number', bot: 'Comet 1100', outcome: outcome)
            ..add('maia $number', bot: 'Maia 1100', outcome: outcome);
        }
        await tester.pumpAndSettle();
        final record = find.textContaining('Your record: ');
        await tester.ensureVisible(record);
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-play-record');
        await tester.tapAndSettle(record);
        await _save(tester, '$prefix-play-records');
        await tester.tapAndSettle(find.text('Close'));
        play.start(
          const GameSetup(
            opponent: MaiaOpponent(1500),
            side: Side.white,
            timeControl: null,
            hasHelp: false,
          ),
          userName: 'You',
        );
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-play-without-help');
        play.close();
        await tester.pumpAndSettle();
        final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
        final library = container.read(gameLibraryProvider.notifier);
        library.delete(container.read(gameLibraryProvider).single.id);
        await _twoPlayers(tester, prefix);
        await _twoBots(tester, prefix);

        final id = tester.addOperaGame();
        tester.library
          ..setSide(id, Side.white)
          ..add(_otherGames.map((pgn) => readGame(pgn).game), userName: 'You');
        final players = container.read(playersProvider.notifier)
          ..see(GameSite.chessCom, 'quiet_knight')
          ..see(GameSite.lichess, 'OpenFile')
          ..see(GameSite.lichess, 'rookie');
        // In a wide window, the first player is open at once.
        web.pages['https://lichess.org/api/games/user/'] = [
          for (final (index, (white, black, winner, time, moves)) in _onlineGames.indexed)
            lichessGame(
              id: 'online0$index',
              white: white,
              black: black,
              winner: winner,
              timeControl: time,
              createdAt: 1766700000000 - index * 40000000,
              moves: moves,
            ),
        ].join('\n');
        await tester.openScreen('Games');
        await _save(tester, '$prefix-games');
        await tester.tapAndSettle(find.text('Board'));
        await _save(tester, '$prefix-games-board-menu');
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        // The next pictures are about the first visit.
        container.read(playersProvider).forEach(players.delete);
        final router = container.read(routerProvider)..go('/games/players/lichess/rookie');
        await tester.pumpAndSettle();
        await tester.pumpAndSettle();
        // On a small screen it is not there before somebody scrolls.
        Future<void> scrollTo(Finder finder) async {
          final list = find.byKey(const PageStorageKey('games'));
          for (var i = 0; finder.evaluate().isEmpty; i++) {
            if (i == 100) fail('There is no ${finder.describeMatch(Plurality.one)}.');
            await tester.drag(list, const Offset(0, -100));
            await tester.pumpAndSettle();
          }
        }

        await _save(tester, '$prefix-player');
        await tester.chooseGames();
        await tester.tapAndSettle(find.byType(GameCard).first);
        await _save(tester, '$prefix-player-chosen');
        router.go('/games/other');
        await tester.pumpAndSettle();
        await scrollTo(gamesOf('Paul Morphy'));
        await tester.ensureVisible(gamesOf('Paul Morphy'));
        await tester.pumpAndSettle();
        await tester.tapAndSettle(gamesOf('Paul Morphy'));
        final report =
            ProviderScope.containerOf(tester.element(find.byType(Scaffold).first))
                .read(reportProvider(id).notifier)
              ..setSide(Side.black)
              ..goToMove(18);
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-report');
        await tester.chooseTab('Moves');
        await _save(tester, '$prefix-report-moves');
        report.startPractice();
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-practice');
        report.stopPractice();
        await tester.pumpAndSettle();

        await tester.chooseTab('Why?');
        await _save(tester, '$prefix-report-why');
        router.go('/games/insights');
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-insights-empty');
        tester
          ..addManyGames(9)
          ..addManyGames(12, side: Side.white)
          ..addManyGames(6, side: Side.white, result: '1/2-1/2');
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-insights');
        router.go('/games/other');
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-games-with-insights');
        router.go('/games/insights');
        await tester.pumpAndSettle();
        for (final part in ['Why your moves were mistakes', 'Over time']) {
          await tester.ensureVisible(find.text(part));
          await tester.pumpAndSettle();
          await _save(tester, '$prefix-insights-${part.toLowerCase().replaceAll(' ', '-')}');
        }
        router.go('/games/insights/finding-unconverted');
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-insights-topic');
        await tester.tapAndSettle(find.byTooltip('Play on from here').first);
        await _save(tester, '$prefix-play-from');

        final training = container.read(trainingProvider.notifier);
        final puzzles = await container.read(puzzlesProvider.future);
        for (var i = 0; i < 60; i++) {
          training.finishPuzzle(puzzles[2500 + 60 * i], isSolved: i % 5 != 2 && i % 7 != 3);
        }
        training
          ..addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3 Nc6 Bc4 Bc5'))
          ..addOpening(const OpeningLine(Side.black, 'd4 Nf6 c4 g6 Nc3 Bg7'))
          ..finishTrap(Trap.legal, isSolved: true);
        await tester.openScreen('Training');
        await _save(tester, '$prefix-training');
        Future<void> saveTraining(String path) async {
          container.read(routerProvider).go('/training/$path');
          await tester.pumpAndSettle();
          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
          await _save(tester, '$prefix-${path.replaceAll('/', '-')}');
        }

        await saveTraining('puzzles');
        await saveTraining('storm');
        final storm = container.read(stormProvider.notifier);
        for (var i = 0; i < 9; i++) {
          final exercise = container.read(stormProvider).run!.exercise;
          final wrong = i == 6 ? wrongMoveIn(exercise) : null;
          await storm.attempt(wrong ?? exercise.solution.move);
          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
        }
        await _save(tester, '$prefix-storm-running');
        storm.stop();
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-storm-over');
        await saveTraining('streak');
        final streak = container.read(streakProvider.notifier);
        // Not every position has a wrong move.
        for (var i = 0; container.read(streakProvider).run!.end == null; i++) {
          final exercise = container.read(streakProvider).run!.exercise;
          final wrong = i >= 3 ? wrongMoveIn(exercise) : null;
          streak.attempt(wrong ?? exercise.solution.move);
          await tester.pump(const Duration(seconds: 1));
          await tester.pump(const Duration(seconds: 1));
          await tester.pumpAndSettle();
        }
        await _save(tester, '$prefix-streak-mistake');
        await tester.tapAndSettle(find.text('See the result'));
        await _save(tester, '$prefix-streak-over');
        await tester.openScreen('Training');
        await tester.openScreen('Training');
        await _save(tester, '$prefix-training-runs');

        container.read(explorerProvider.notifier).open(Opening.gameOf('e4 e5 Nf3 Nc6 Bc4'));
        for (final path in ['openings', 'traps', 'traps/legal', 'progress']) {
          await saveTraining(path);
        }

        await tester.openScreen('Settings');
        await _save(tester, '$prefix-settings');
        for (final part in SettingsPart.values) {
          await tester.openAt(part.location);
          await _save(tester, '$prefix-settings-${part.name}');
        }
        await tester.openAt(SettingsPart.appearance.location);
        for (final colors in [AppColors.blue, AppColors.violet, AppColors.green, AppColors.brown]) {
          await container.read(appColorsProvider.notifier).select(colors);
          await tester.pumpAndSettle();
          await _save(tester, '$prefix-settings-${colors.name}');
        }
        await container.read(appColorsProvider.notifier).select(AppColors.petrol);
        await tester.pumpAndSettle();

        final marks = container.read(markSettingsProvider.notifier);
        for (final kind in [MarkKind.pin, MarkKind.mateThreat, MarkKind.trapped]) {
          await marks.turnOnAt(MarkPlace.playing, kind);
        }
        for (final (page, count) in [('', 1), ('/threats', 4), ('/key-elements', 8)]) {
          await tester.openAt('/settings/board/marks$page');
          for (var i = 1; i <= count; i++) {
            await _save(tester, '$prefix-marks${page.replaceAll('/', '-')}-$i');
            if (i < count) await tester.tapAndSettle(find.text('Next'));
          }
        }
        for (final kind in MarkKind.values) {
          await marks.turnOnAt(MarkPlace.analysing, kind);
        }
        await tester.openBoard();
        await tester.show(_positionForMarks);
        engine
          ..report(14, ['cp 20 pv d3e4'])
          ..finish();
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-marks-board');
        debugDefaultTargetPlatformOverride = null;
        debugDisableShadows = true;
      });
    }
  }

  // The colours that suit a reader best are among them.
  for (final (screen, theme, colors) in [
    (Screens.phone, 'light', AppColors.paper),
    (Screens.phone, 'dark', AppColors.slate),
    (Screens.smallPhone, 'dark', AppColors.petrol),
    (Screens.desktop, 'light', AppColors.petrol),
    (Screens.desktop, 'dark', AppColors.slate),
    (Screens.tablet, 'light', AppColors.paper),
  ]) {
    final prefix = 'books-${screen.width.toInt()}-$theme-${colors.name}';
    testWidgets(prefix, (tester) async {
      debugDisableShadows = false;
      if (screen == Screens.desktop) debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      storePreferences({
        PreferenceKey.themeMode.storageKey: theme,
        PreferenceKey.appColors.storageKey: colors.name,
        PreferenceKey.boardColors.storageKey: switch (colors) {
          AppColors.paper => 'sand',
          AppColors.slate => 'marble',
          _ => 'petrol',
        },
      });
      await tester.startApp(screen: screen, onBoard: false);
      await tester.openScreen('Books');
      await _save(tester, '$prefix-empty');
      final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
      final shelf = container.read(bookShelfProvider.notifier);
      Future<String?> add(String name, String pgn) =>
          shelf.add((name: name, bytes: utf8.encode(pgn)));
      await add('Endgames_for_everyone.pgn', '1. e4 *\n\n$bookPgn');
      final id = await add('Gems_of_the_masters.pgn', '$bookPgn\n$_operaGame');
      await tester.openAt('/books/$id/1');
      final place = (book: id!, number: 1);
      final reader = container.read(readerProvider(place).notifier);
      reader.goTo(container.read(readerProvider(place))!.game.toEnd().moves[2]);
      await tester.pumpAndSettle();
      await _save(tester, '$prefix-game');
      reader.back();
      await tester.pumpAndSettle();
      await _save(tester, '$prefix-branches');
      reader.guess();
      reader.playMove(const NormalMove(from: Square.d2, to: Square.d3));
      await tester.pumpAndSettle();
      await _save(tester, '$prefix-guess');
      await tester.tapAndSettle(find.byTooltip('More'));
      await tester.tapAndSettle(find.text('Reading settings'));
      await _save(tester, '$prefix-settings');
      await tester.tapAndSettle(find.text('Close'));
      final star = find.byTooltip('Mark this game');
      // On a narrow phone it is in the menu.
      if (star.evaluate().isEmpty) {
        await tester.chooseFromMenu('Mark this game');
      } else {
        await tester.tapAndSettle(star);
      }
      await tester.openAt('/books/$id');
      await _save(tester, '$prefix-contents');
      await tester.openAt('/books');
      await _save(tester, '$prefix-shelf');
      await tester.openAt(SettingsPart.appearance.location);
      await _save(tester, '$prefix-appearance');
      await tester.pump(const Duration(seconds: 1));
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
    });
  }

  // The engine, with everything that can be chosen for it.
  for (final (screen, theme) in [
    (Screens.phone, 'dark'),
    (Screens.smallPhone, 'light'),
    (Screens.desktop, 'dark'),
    (Screens.desktop, 'light'),
  ]) {
    final prefix = 'engine-${screen.width.toInt()}-$theme';
    testWidgets(prefix, (tester) async {
      debugDisableShadows = false;
      final isDesktop = screen == Screens.desktop;
      if (isDesktop) debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      storePreferences({PreferenceKey.themeMode.storageKey: theme});
      final computer = FakeComputer();
      await tester.startApp(screen: screen, overrides: computer.overrides);
      final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
      final list = find.byType(Scrollable).last;

      final game = tester.library.add([readGame(_operaGame).game]).single.id;
      await tester.openAt('/games/$game');
      await _save(tester, '$prefix-no-report');
      final id = tester.addOperaGame();
      await tester.openAt('/games/$id');
      await tester.scrollTo(find.text('Make a deep report'), list);
      await _save(tester, '$prefix-report');

      await tester.openAt(EngineOptions.path);
      await _save(tester, '$prefix-advanced');
      if (isDesktop) {
        await tester.scrollTo(find.text('Choose a folder'), list);
        await tester.tapAndSettle(find.text('Choose a folder'));
        await tester.scrollTo(find.text('Choose an engine'), list);
        await tester.tapAndSettle(find.text('Choose an engine'));
        computer.answer();
        await tester.pumpAndSettle();
      }
      await tester.drag(list, const Offset(0, -4000));
      await tester.pumpAndSettle();
      await _save(tester, '$prefix-advanced-below');
      if (isDesktop) {
        await tester.openBoard();
        await tester.tapAndSettle(_engineSwitch);
        computer.running!.report(24, [
          'cp 31 pv e2e4 e7e5 g1f3 b8c6 f1b5 a7a6 b5a4 g8f6 e1h1 f8e7',
          'cp 19987 pv d2d4 g8f6 c2c4 e7e6 g1f3 d7d5 b1c3 f8e7',
          'cp 22 pv g1f3 d7d5 d2d4 g8f6 c2c4 e7e6 b1c3 f8e7',
        ]);
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-own-engine');
        computer.running!.die();
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-own-engine-failed');
        computer.tablebases = const UnusableTablebases(
          TablebaseProblem.damaged,
          file: 'KRPPvKRP.rtbw',
        );
        container.invalidate(tablebasesProvider);
        await tester.pumpAndSettle();
        await tester.openAt(EngineOptions.path);
        await tester.drag(list, const Offset(0, -4000));
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-advanced-failed');
      }
      // The message goes away by itself.
      await tester.pump(const Duration(seconds: 10));
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
    });
  }

  for (final (name, screen) in [
    ('phone', Screens.phone),
    ('small', Screens.smallPhone),
    ('tablet', Screens.tablet),
    ('desktop', Screens.desktop),
  ]) {
    testWidgets('gallery-$name', (tester) async {
      Future<void> showPictures() async {
        // Decoding takes real time, and a page asks for more pictures once it is there.
        for (var i = 0; i < 4; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
          await tester.pumpAndSettle();
        }
      }

      final pieces = PieceDesign.values.firstWhere((design) => design.name == 'tatiana_wood');
      await tester.runAsync(pieces.load);
      storePreferences({
        PreferenceKey.boardColors.storageKey: 'wood3',
        PreferenceKey.pieceDesign.storageKey: pieces.name,
        PreferenceKey.boardBorder.storageKey: 'shown',
      });
      await tester.startApp(screen: screen);
      await tester.show(readGame(_operaGame).game.toEnd());
      await showPictures();
      await _save(tester, 'gallery-$name-board');
      await tester.openAt(SettingsPart.board.location);
      await showPictures();
      await _save(tester, 'gallery-$name-settings');
      await tester.openAt(BoardGallery.path);
      await showPictures();
      await _save(tester, 'gallery-$name-boards');
      await tester.tapAndSettle(find.widgetWithText(ChoiceChip, 'Wood'));
      await showPictures();
      await _save(tester, 'gallery-$name-wood');
      await tester.openAt(SettingsPart.board.location);
      await tester.openAt(BoardGallery.piecesPath);
      await showPictures();
      await _save(tester, 'gallery-$name-pieces');
    });
  }

  // The settings for the statistics.
  for (final (name, screen) in [
    ('phone', Screens.phone),
    ('small', Screens.smallPhone),
    ('tablet', Screens.tablet),
    ('desktop', Screens.desktop),
  ]) {
    for (final theme in ['light', 'dark']) {
      for (final textSize in [1.0, 2.0]) {
        final prefix = 'statistics-$name-$theme${textSize == 1 ? '' : '-large'}';
        testWidgets(prefix, (tester) async {
          debugDisableShadows = false;
          if (screen == Screens.desktop) {
            debugDefaultTargetPlatformOverride = TargetPlatform.windows;
          }
          tester.platformDispatcher.textScaleFactorTestValue = textSize;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          storePreferences({PreferenceKey.themeMode.storageKey: theme});
          await onStatistics(
            tester,
            screen,
            (page) => _save(tester, '$prefix-${page.split(', ').last.replaceAll(' ', '-')}'),
          );
          debugDefaultTargetPlatformOverride = null;
          debugDisableShadows = true;
        });
      }
    }
  }

  for (final (name, size, theme) in [
    ('phone', Screens.phone, 'light'),
    ('phone', Screens.phone, 'dark'),
    ('desktop', Screens.desktop, 'light'),
  ]) {
    final prefix = 'played-$name-$theme';
    testWidgets(prefix, (tester) async {
      storePreferences({PreferenceKey.themeMode.storageKey: theme});
      await tester.startApp(screen: size, onBoard: false);
      final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
      container.read(playersProvider.notifier)
        ..see(GameSite.chessCom, 'rookie_too')
        ..see(GameSite.lichess, 'rookie');
      const lines = [
        ('1. e4 e5 2. Nf3 Nc6 3. Bb5 a6', 9, 'white'),
        ('1. e4 e5 2. Nf3 Nc6 3. Bc4 Bc5', 6, 'black'),
        ('1. e4 c5 2. Nf3 d6 3. d4 cxd4', 8, 'white'),
        ('1. e4 e6 2. d4 d5', 5, null),
        ('1. d4 d5 2. c4 e6', 4, 'black'),
        ('1. Nf3 d5 2. g3 Nf6', 2, 'white'),
      ];
      var number = 0;
      web.pages['https://lichess.org/api/games/user/rookie'] = [
        for (final (moves, count, winner) in lines)
          for (var i = 0; i < count; i++)
            lichessGame(
              id: 'game${1000 + number++}',
              white: 'rookie',
              black: ['knightowl', 'endgamer', 'tempo'][i % 3],
              winner: i.isEven ? winner : (winner == 'white' ? 'black' : 'white'),
              createdAt: 1766700000000 - number * 90000000,
              moves: moves,
            ),
      ].join('\n');
      web.pages['https://lichess.org/api/user/rookie/rating-history'] = jsonEncode([
        for (final (kind, start) in [('Blitz', 1310), ('Rapid', 1450)])
          {
            'name': kind,
            'points': [
              for (var i = 0; i < 40; i++)
                [2023 + i ~/ 14, i * 7 % 12, 1 + i % 27, start + i * 6 + (i * 37 % 50)],
            ]..sort((a, b) => (a[0] * 400 + a[1] * 31 + a[2]) - (b[0] * 400 + b[1] * 31 + b[2])),
          },
      ]);
      await tester.openAt('/games/players/lichess/rookie');
      await _save(tester, '$prefix-player');
      await tester.openAt('/games/players/lichess/rookie/plays');
      await container
          .read(openingLoaderProvider(const GamesOfPlayer(GameSite.lichess, 'rookie')).notifier)
          .load();
      await tester.pumpAndSettle();
      await _save(tester, '$prefix-openings');
      await tester.drag(find.byType(ListView).last, const Offset(0, -330));
      await tester.pumpAndSettle();
      await _save(tester, '$prefix-openings-below');
      await tester.drag(find.byType(ListView).last, const Offset(0, -3000));
      await tester.pumpAndSettle();
      await _save(tester, '$prefix-openings-more');
      container.read(findGamesProvider)(
        Opening.gameOf('e4 e5 Nf3').position,
        group: const GamesOfPlayer(GameSite.lichess, 'rookie'),
      );
      await tester.pumpAndSettle();
      await _save(tester, '$prefix-found');
      await tester.tapAndSettle(find.byTooltip('Close').last);
      await tester.openAt('/games/players/lichess/rookie/ratings');
      await _save(tester, '$prefix-ratings');
      await tester.openAt('/games/players/lichess/rookie');
      await tester.tapAndSettle(find.byTooltip('More').hitTestable());
      await tester.tapAndSettle(find.text('Add another account'));
      await _save(tester, '$prefix-join');
      await tester.tapAndSettle(find.widgetWithText(ListTile, 'rookie_too'));
      await _save(tester, '$prefix-person');
      await tester.openAt('/games');
      await _save(tester, '$prefix-players');
    });
  }

  for (final (name, size, theme) in [
    ('phone', Screens.phone, 'dark'),
    ('phone', Screens.phone, 'light'),
    ('desktop', Screens.desktop, 'dark'),
  ]) {
    final prefix = 'repertoire-$name-$theme';
    testWidgets(prefix, (tester) async {
      storePreferences({PreferenceKey.themeMode.storageKey: theme});
      await tester.startApp(screen: size, onBoard: false);
      final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
      final repertoires = container.read(savedRepertoiresProvider.notifier);
      final id = repertoires.add(
        'Italian Game',
        Repertoire(
          Side.white,
          readGame(
            '1. e4 e5 (1... c5 2. Nf3 d6 (2... Nc6 3. Bb5) 3. d4 cxd4 4. Nxd4) (1... e6 2. d4 d5 3. Nc3) '
            '2. Nf3 Nc6 (2... d6 3. d4) 3. Bc4 Bc5 (3... Nf6 4. d3) 4. c3 *',
          ).game,
        ),
      );
      repertoires.add(
        'Against 1. d4',
        Repertoire(Side.black, readGame('1. d4 Nf6 2. c4 e6 *').game),
      );
      await tester.openAt('/training/repertoire');
      await _save(tester, '$prefix-list');
      await tester.openAt('/training/repertoire/$id');
      await _save(tester, '$prefix-start');
      container.read(repertoireBoardProvider(id).notifier).open(Opening.gameOf('e4'));
      await tester.pumpAndSettle();
      await _save(tester, '$prefix-replies');
      container.read(repertoireBoardProvider(id).notifier).open(Opening.gameOf('e4 c6 d4'));
      await tester.pumpAndSettle();
      await _save(tester, '$prefix-keep');
    });
  }

  testWidgets('board colours and piece designs', (tester) async {
    for (final (index, colors) in BoardDesign.own.indexed) {
      storePreferences({
        PreferenceKey.boardColors.storageKey: colors.name,
        PreferenceKey.pieceDesign.storageKey:
            PieceDesign.inPackage[index % PieceDesign.inPackage.length].name,
      });
      await tester.startApp();
      final game = readGame(_operaGame).game.toEnd();
      await tester.show(game.goTo(game.moves[27]));
      await _save(tester, 'design-${index + 1}');
    }
  });
}

/// Two people who share the device.
Future<void> _twoPlayers(WidgetTester tester, String prefix) async {
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final play = container.read(playProvider.notifier);
  await tester.tapAndSettle(find.text('Two players'));
  await container.read(playerNameProviders[Side.white]!.notifier).select('Ada');
  await container.read(playerNameProviders[Side.black]!.notifier).select('Charles');
  await container.read(timeControlProvider.notifier).select(const TimeControl(5, 0));
  await tester.pumpAndSettle();
  await _save(tester, '$prefix-people-setup');
  final last = find.text('Play from a position');
  await tester.scrollUntilVisible(last, 200, scrollable: _choicesOf<PeopleSetup>());
  await tester.pumpAndSettle();
  await _save(tester, '$prefix-people-setup-end');
  await tester.tapAndSettle(startGameButton);
  await tester.tapMoves(['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5', 'a7a6', 'b5c6']);
  await _save(tester, '$prefix-people');
  for (final turning in [Turning.board, Turning.pieces]) {
    await container.read(turningProvider.notifier).select(turning);
    await tester.pumpAndSettle();
    await _save(tester, '$prefix-people-turned-${turning.name}');
  }
  await tester.tapAndSettle(find.byTooltip('More'));
  await _save(tester, '$prefix-people-menu');
  await tester.tapAndSettle(find.text('Resign'));
  await _save(tester, '$prefix-people-resign');
  await tester.tapAndSettle(find.widgetWithText(ListTile, 'Charles'));
  await _save(tester, '$prefix-people-over');
  await container.read(turningProvider.notifier).select(Turning.nothing);
  await container.read(timeControlProvider.notifier).select(null);
  await _putAway(tester, play);
}

/// What scrolls on a page before a game. The navigation can scroll too.
Finder _choicesOf<T>() =>
    find.descendant(of: find.byType(T), matching: find.byType(Scrollable)).first;

/// Two bots, while the user watches.
Future<void> _twoBots(WidgetTester tester, String prefix) async {
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final play = container.read(playProvider.notifier);
  await tester.tapAndSettle(find.text('Two bots'));
  await _save(tester, '$prefix-bots-setup');
  final bar = find.text('Evaluation bar');
  await tester.scrollUntilVisible(bar, 300, scrollable: _choicesOf<BotsSetup>());
  await tester.pumpAndSettle();
  await tester.tapAndSettle(bar);
  final last = find.text('Play from a position');
  await tester.scrollUntilVisible(last, 300, scrollable: _choicesOf<BotsSetup>());
  await tester.pumpAndSettle();
  await _save(tester, '$prefix-bots-setup-end');
  final start = container.read(playStartProvider.notifier)..select(Chess960.start(0), Side.white);
  await tester.pumpAndSettle();
  await _save(tester, '$prefix-bots-setup-position');
  start.clear();
  await tester.pumpAndSettle();
  maia.moves.addAll(['e2e4', 'e7e5', 'd1h5', 'b8c6']);
  await tester.tapAndSettle(startGameButton);
  for (var move = 0; move < 4; move++) {
    await tester.pump(MatchSpeed.normal.shortestMove);
    await tester.pumpAndSettle();
    // Asked only once, because the bots play what it expects.
    if (move == 0) {
      engine
        ..report(14, ['cp 85 pv e2e4 e7e5 d1h5 b8c6'])
        ..finish();
    }
  }
  await _save(tester, '$prefix-bots');
  await tester.tapAndSettle(find.byTooltip('Pause'));
  await _save(tester, '$prefix-bots-paused');
  await tester.tapAndSettle(find.byTooltip('More'));
  await _save(tester, '$prefix-bots-menu');
  await tester.tapAndSettle(find.byTooltip('More'));
  await _putAway(tester, play);
  await container.read(matchBarProvider.notifier).select(false);
  await tester.tapAndSettle(find.text('Computer'));
}

/// Leaves nothing for the pictures that follow.
Future<void> _putAway(WidgetTester tester, PlayController play) async {
  play.close();
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  container
      .read(gameLibraryProvider)
      .forEach((game) => container.read(gameLibraryProvider.notifier).delete(game.id));
  await tester.pumpAndSettle();
}

Future<void> _save(WidgetTester tester, String name) => tester.runAsync(() async {
  final screen = tester.binding.renderViews.single;
  final image = await (screen.debugLayer! as OffsetLayer).toImage(screen.paintBounds);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  File('build/screenshots/$name.png')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
});

final _engineSwitch = find.widgetWithText(OutlinedButton, 'Engine');
