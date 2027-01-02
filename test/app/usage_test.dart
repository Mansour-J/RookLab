// Goes through the app, and checks what is counted on the way.
// STATISTICS.md says what each event is for.
import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:dartchess/dartchess.dart' show Board, Side;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/usage_watcher.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/editor_board.dart';
import 'package:rooklab/chessboard/play_from.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/engine/tablebases.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/openings/openings_screen.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/game_switches.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/settings/theme_mode.dart';
import 'package:rooklab/features/training/storm_controller.dart';
import 'package:rooklab/features/training/streak_controller.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/report_kind.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/sheets/open_sheet.dart';
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';
import 'package:rooklab/updates/updates.dart';

import '../support/app.dart';
import '../support/books.dart';
import '../support/chess.dart';
import '../support/downloads.dart';
import '../support/engine.dart';
import '../support/engine_options.dart';
import '../support/exercises.dart';
import '../support/games.dart';
import '../support/own_puzzles.dart';
import '../support/pictures.dart';
import '../support/post_hog.dart';
import '../support/puzzles.dart';
import '../support/spaced.dart';
import '../support/web.dart';
import '../support/woodpecker.dart';

/// How the app learns that the user turns to something else, and that they come back.
const _ways = [
  (
    where: 'elsewhere',
    leaving: [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused],
    returning: [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed],
  ),
  (
    where: 'in a window beside it',
    leaving: [AppLifecycleState.inactive],
    returning: [AppLifecycleState.resumed],
  ),
  // The app comes into sight again when that one is moved, but the user is still there.
  (
    where: 'in a window that covered it',
    leaving: [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.inactive],
    returning: [AppLifecycleState.resumed],
  ),
];

/// What the app keeps about somebody who has had it for long.
const _somebody = '{"version": 1, "id": "somebody", "since": 0, "waiting": []}';

late FakePostHog _postHog;

/// The events that have a test here.
final _tested = <EventKind>{};

/// The names of the events that were counted in this test.
final _seen = <String>{};

/// Checks when [kind] is counted, and what is said about it.
void _testEvent(
  EventKind kind,
  String description,
  Future<void> Function(WidgetTester tester) test,
) {
  _tested.add(kind);
  testWidgets('${kind.key} $description', (tester) async {
    _postHog = FakePostHog();
    _seen.clear();
    await test(tester);
    expect(_seen, contains(kind.key));
  });
}

extension on WidgetTester {
  /// Starts the app for somebody who has had it for long. After an hour, nothing is counted by itself any more
  /// in this visit.
  Future<void> startCounted({
    Size screen = Screens.phone,
    DownloadStore? downloads,
    EngineDevice? device,
    List<Override> overrides = const [],
  }) async {
    savedTexts['statistics.json'] = _somebody;
    await startApp(
      screen: screen,
      onBoard: false,
      postHog: _postHog,
      downloads: downloads,
      device: device,
      overrides: overrides,
    );
    await pump(const Duration(hours: 1));
    await takeTold();
  }

  /// Everything that was sent since the last time that somebody asked. Nothing else ever is, so tests look at
  /// all of it.
  Future<List<String>> takeTold() async {
    await pump(const Duration(seconds: 10));
    final told = _postHog.told;
    _seen.addAll([for (final event in _postHog.events) event['event']! as String]);
    _postHog.clear();
    return told;
  }

  PlayController get play => container().read(playProvider.notifier);

  /// Starts a game without going through the choices, and without the engine if that is not the opponent.
  Future<void> startGame(Opponent opponent, {TimeControl? time}) async {
    await openAt('/play');
    play.start(
      GameSetup(opponent: opponent, side: Side.white, timeControl: time, hasHelp: false),
      userName: 'Ada',
    );
    await pumpAndSettle();
  }

  Future<void> playAndWait(List<String> moves) async {
    for (final uci in moves) {
      await tapMoves([uci]);
      await letOtherSideMove();
    }
  }
}

void main() {
  _testEvent(EventKind.visitStart, 'says about how long somebody has had the app', (tester) async {
    Future<List<String>> restart() async {
      await tester.startApp(onBoard: false, postHog: _postHog);
      return tester.takeTold();
    }

    expect(await restart(), ['app:visit_start {days_of_use: 0}']);
    await tester.pump(const Duration(days: 8));
    await tester.takeTold();
    expect(await restart(), ['app:visit_start {days_of_use: 7-29}']);

    // Whoever had it before it counted anything is not new either.
    tester.library.add([readGame(operaGame).game]);
    final aWhileAgo = clock.now().subtract(const Duration(days: 40));
    database.execute('UPDATE games SET added_at = ?', [aWhileAgo.millisecondsSinceEpoch]);
    savedTexts.clear();
    expect(await restart(), ['app:visit_start {days_of_use: 30+}']);
  });

  for (final (:where, :leaving, :returning) in _ways) {
    _testEvent(EventKind.visitStart, 'begins again after half an hour $where', (tester) async {
      await tester.startCounted();
      await tester.openAt('/training/puzzles');
      expect(await tester.takeTold(), ['app:area_use {area: puzzles}']);

      await tester.changeLifecycle(leaving);
      await tester.pump(const Duration(minutes: 29));
      await tester.changeLifecycle(returning);
      expect(await tester.takeTold(), isEmpty);

      await tester.changeLifecycle(leaving);
      await tester.pump(const Duration(minutes: 31));
      await tester.changeLifecycle(returning);
      expect(await tester.takeTold(), [
        'app:visit_start {days_of_use: 30+}',
        'app:area_use {area: puzzles}',
      ]);
    });

    _testEvent(EventKind.visitContinue, 'does not count the minutes $where', (tester) async {
      await tester.startCounted();
      await tester.startApp(onBoard: false, postHog: _postHog);
      await tester.pump(const Duration(seconds: 40));
      expect(await tester.takeTold(), ['app:visit_start {days_of_use: 30+}']);
      await tester.pump(const Duration(seconds: 5));
      await tester.changeLifecycle(leaving);
      await tester.pump(const Duration(minutes: 20));
      await tester.changeLifecycle(returning);
      await tester.pump(const Duration(seconds: 5));
      expect(await tester.takeTold(), ['app:visit_continue {minutes: 1}']);
      await tester.pump(const Duration(minutes: 3, seconds: 30));
      expect(await tester.takeTold(), isEmpty);
      await tester.pump(const Duration(hours: 5));
      expect(await tester.takeTold(), [
        'app:visit_continue {minutes: 5}',
        'app:visit_continue {minutes: 15}',
        'app:visit_continue {minutes: 60}',
      ]);
    });
  }

  _testEvent(EventKind.areaUse, 'names each part of the app once in a visit', (tester) async {
    await tester.startCounted();
    for (final (location, area) in [
      ('/board', 'board'),
      ('/games/other', 'games'),
      ('/games/insights', 'insights'),
      ('/training/puzzles', 'puzzles'),
      ('/training/streak', 'streak'),
      ('/training/storm', 'storm'),
      ('/training/games/mistakes', 'mistakes'),
      ('/training/openings', 'openings'),
      ('/training/traps', 'traps'),
      ('/training/games/own', 'own_puzzles'),
      ('/training/studies', 'studies'),
      ('/training/scan', 'scan'),
    ]) {
      await tester.openAt(location);
      expect(await tester.takeTold(), ['app:area_use {area: $area}'], reason: location);
    }
    await tester.openAt('/games/other');
    await tester.openAt('/training/puzzles');
    expect(await tester.takeTold(), isEmpty);
  });

  _testEvent(
    EventKind.areaUse,
    'names the engine, a game, a book and the look when they are used',
    (tester) async {
      await tester.startCounted();
      for (final destination in ['Play', 'Books', 'Settings', 'Games', 'Today']) {
        await tester.openScreen(destination);
      }
      expect(await tester.takeTold(), isEmpty);

      final id = await tester.container().read(bookShelfProvider.notifier).add((
        name: 'Secret.pgn',
        bytes: utf8.encode(bookPgn),
      ));
      await tester.openAt('/books/$id');
      expect(await tester.takeTold(), isEmpty);
      await tester.openAt('/books/$id/1');
      expect(await tester.takeTold(), ['app:area_use {area: books}']);

      await tester.openBoard();
      await tester.container().read(engineIsOnProvider.notifier).select(true);
      await tester.pumpAndSettle();
      expect(await tester.takeTold(), ['app:area_use {area: board}']);
      engine.report(12, ['cp 20 pv e2e4', 'cp 10 pv d2d4', 'cp 0 pv c2c4']);
      await tester.pumpAndSettle();
      expect(await tester.takeTold(), ['app:area_use {area: engine}']);

      await tester.container().read(soundIsOnProvider.notifier).select(false);
      expect(await tester.takeTold(), isEmpty);
      await tester.container().read(themeModeProvider.notifier).select(ThemeMode.dark);
      expect(await tester.takeTold(), ['app:area_use {area: look}']);

      await tester.startGame(const MaiaOpponent(1500));
      expect(await tester.takeTold(), contains('app:area_use {area: play}'));
    },
  );

  _testEvent(EventKind.downloadFinish, 'says how a download has ended', (tester) async {
    final downloads = FakeDownloads();
    await tester.startCounted(downloads: downloads);
    Finder inPopup(String text) =>
        find.descendant(of: find.byType(AlertDialog), matching: find.text(text));
    Future<void> ask() async {
      await tester.container().read(engineIsOnProvider.notifier).select(false);
      await tester.pumpAndSettle();
      await tester.container().read(engineIsOnProvider.notifier).select(true);
      await tester.pumpAndSettle();
    }

    await tester.openBoard();
    await ask();
    await tester.tapAndSettle(inPopup('Not now'));
    expect(await tester.takeTold(), [
      'app:area_use {area: board}',
      'app:download_finish {download: stockfish, outcome: refused}',
    ]);

    await ask();
    await tester.tapAndSettle(inPopup('Download'));
    await tester.tapAndSettle(inPopup('Cancel'));
    expect(await tester.takeTold(), [
      'app:download_finish {download: stockfish, outcome: cancelled}',
    ]);

    await ask();
    await tester.tapAndSettle(inPopup('Download'));
    downloads.fail(Download.stockfish, DownloadProblem.noRoom);
    await tester.pumpAndSettle();
    expect(await tester.takeTold(), [
      'app:download_finish {download: stockfish, outcome: failed}',
      'app:action_fail {part: download, problem: no_room}',
    ]);

    await tester.tapAndSettle(inPopup('Try again'));
    downloads
      ..receive(Download.stockfish, 1)
      ..finish(Download.stockfish);
    await tester.pumpAndSettle();
    expect(await tester.takeTold(), ['app:download_finish {download: stockfish, outcome: done}']);
  });

  _testEvent(EventKind.downloadFinish, 'says that the app was closed in the middle', (
    tester,
  ) async {
    savedTexts['statistics.json'] = _somebody;
    await tester.startApp(
      onBoard: false,
      postHog: _postHog,
      downloads: FakeDownloads({Download.maia})..cutOff.add(Download.puzzlesAll),
    );
    // The app counts this while it is loaded, which the clock of the test knows nothing about. So it does not wait.
    await tester.changeLifecycle([AppLifecycleState.inactive]);
    expect(
      await tester.takeTold(),
      unorderedEquals([
        'app:visit_start {days_of_use: 30+}',
        'app:download_finish {download: puzzles_all, outcome: failed}',
        'app:action_fail {part: download, problem: app_closed}',
      ]),
    );
  });

  _testEvent(EventKind.downloadFinish, 'knows whoever goes back from who waits', (tester) async {
    final downloads = FakeDownloads();
    await tester.startCounted(downloads: downloads);
    await tester.openAt('/play');
    final start = startGameButton;
    await tester.ensureVisible(start);
    await tester.tapAndSettle(start);
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(await tester.takeTold(), [
      'app:download_finish {download: maia, outcome: refused}',
      'app:download_finish {download: stockfish, outcome: refused}',
    ]);

    await tester.tapAndSettle(start);
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Download'));
    await tester.tapAndSettle(find.text('Continue in the background'));
    expect(await tester.takeTold(), isEmpty);
  });

  _testEvent(EventKind.actionFail, 'says which part had a problem, and which kind it was', (
    tester,
  ) async {
    await tester.startCounted();
    await tester.openAt('/games/players/lichess/nobody');
    web.problem = OnlineProblem.tooManyRequests;
    // The second time says nothing new.
    for (var i = 0; i < 2; i++) {
      await tester.tapAndSettle(find.text('New games'));
    }
    expect(await tester.takeTold(), [
      'app:area_use {area: games}',
      'app:action_fail {part: lichess, problem: no_such_player}',
      'app:action_fail {part: lichess, problem: too_many_requests}',
    ]);

    await tester.container().read(updatesProvider.notifier).check('1.0.0');
    expect(await tester.takeTold(), ['app:action_fail {part: update, problem: site_failed}']);

    await tester.openFeedback();
    await tester.enterText(find.byType(TextField).first, 'Nobody gets this.');
    await tester.pump();
    await tester.tapAndSettle(find.text('Send'));
    await tester.tapAndSettle(find.text('Cancel'));
    expect(await tester.takeTold(), [
      'settings:feedback_open',
      'app:action_fail {part: feedback, problem: too_many_requests}',
    ]);
  });

  _testEvent(EventKind.areaUse, "says nothing about an engine of the user's own", (tester) async {
    const own = OwnEngine(path: 'D:/some.exe', name: 'Some engine', computer: 'this computer');
    storePreferences({PreferenceKey.ownEngine.storageKey: own.write()});
    final computer = FakeComputer();
    await tester.startCounted(device: FakeComputer.device, overrides: computer.overrides);
    await tester.openBoard();
    await tester.container().read(engineIsOnProvider.notifier).select(true);
    await tester.pumpAndSettle();
    expect(computer.running!.isSearching, isTrue);
    expect(await tester.takeTold(), ['app:area_use {area: board}']);

    // Its troubles are not those of the app.
    Future<void> chooseAgain() async {
      await tester.container().read(ownEngineProvider.notifier).select(null);
      await tester.container().read(ownEngineProvider.notifier).select(own);
      await tester.pumpAndSettle();
    }

    Set<EngineTrouble> troubles() => tester.container().read(engineTroublesProvider);
    computer.running!.die();
    await tester.pumpAndSettle();
    expect(troubles(), {EngineTrouble.ownEngine});
    computer.start = null;
    await chooseAgain();
    expect(troubles(), {EngineTrouble.ownEngine});
    computer.tablebases = const UnusableTablebases(TablebaseProblem.gone);
    await tester.container().read(tablebaseFolderProvider.notifier).select('D:/tablebases');
    await tester.pumpAndSettle();
    expect(troubles(), {EngineTrouble.ownEngine, EngineTrouble.tablebases});
    await tester.container().read(programCheckProvider.notifier).check('D:/none.exe');
    expect(await tester.takeTold(), isEmpty);

    // What it finds out counts like what Stockfish does, and nobody can tell which one it was.
    computer.start = FakeEngine.new;
    await chooseAgain();
    computer.running!.report(12, ['cp 20 pv e2e4', 'cp 10 pv d2d4', 'cp 0 pv c2c4']);
    await tester.pumpAndSettle();
    expect(find.text('Some engine'), findsOneWidget);
    expect(await tester.takeTold(), ['app:area_use {area: engine}']);
  });

  _testEvent(EventKind.actionFail, 'knows when the engine or Maia has stopped working', (
    tester,
  ) async {
    await tester.startCounted();
    await tester.openBoard();
    await tester.container().read(engineIsOnProvider.notifier).select(true);
    await tester.pumpAndSettle();
    engine.die();
    await tester.pumpAndSettle();
    expect(await tester.takeTold(), [
      'app:area_use {area: board}',
      'error: EngineException, the engine: It ended unexpectedly',
      'app:action_fail {part: engine, problem: failed}',
    ]);

    maia.isBroken = true;
    await tester.startGame(const MaiaOpponent(1500));
    await tester.playAndWait(['e2e4']);
    expect(await tester.takeTold(), contains('app:action_fail {part: maia, problem: failed}'));
    expect(tester.takeException(), isStateError);
  });

  _testEvent(
    EventKind.actionFail,
    'also counts what went wrong before anything was on the screen',
    (tester) async {
      savedTexts['statistics.json'] = _somebody;
      await tester.startApp(
        onBoard: false,
        postHog: _postHog,
        openGames: () async => throw StateError('No room'),
      );
      expect(tester.takeException(), isStateError);
      expect(await tester.takeTold(), [
        'app:visit_start {days_of_use: 30+}',
        'app:action_fail {part: storage, problem: failed}',
      ]);
    },
  );

  _testEvent(EventKind.sourceAdd, 'says where the first games came from', (tester) async {
    await tester.startCounted();
    web.pages['https://lichess.org/api/games/user/ada'] = lichessGame(id: 'aaaaaaaa');
    for (var i = 0; i < 2; i++) {
      await tester.openAt('/games/players/lichess/ada');
      await tester.openAt('/games');
    }
    expect(await tester.takeTold(), [
      'app:area_use {area: games}',
      'games:source_add {source: lichess}',
    ]);

    FakeClipboard(tester.binding.defaultBinaryMessenger).text =
        '[White "Secret"]\n\n1. e4 *\n\n[White "Name"]\n\n1. d4 *';
    for (var i = 0; i < 2; i++) {
      await tester.tapAndSettle(find.text('Import games'));
      await tester.tapAndSettle(find.text('Paste'));
      await tester.tapAndSettle(find.text('Import 2 games'));
      await tester.openAt('/games');
    }
    expect(await tester.takeTold(), ['games:source_add {source: file}']);
  });

  _testEvent(EventKind.playerClaim, 'says on which site somebody plays', (tester) async {
    await tester.startCounted();
    web.pages['https://lichess.org/api/games/user/ada'] = lichessGame(id: 'aaaaaaaa');
    await tester.openAt('/games/players/lichess/ada');
    await tester.takeTold();
    await tester.pressThisIsMe();
    expect(await tester.takeTold(), ['games:player_claim {source: lichess}']);
  });

  _testEvent(EventKind.analysisFinish, 'counts the first game, and the tenth', (tester) async {
    await tester.startCounted();
    tester.library.add([
      for (var i = 0; i < 11; i++) readGame('[White "Player $i"]\n\n1. e4 *').game,
    ]);
    await tester.openAt('/games/other');
    expect(find.text('11 games not analysed'), findsOneWidget);
    await tester.tap(find.text('Analyse'));
    await tester.pump();
    await tester.pump();
    await tester.analyseEverything();
    expect(await tester.takeTold(), [
      'app:area_use {area: games}',
      'games:analysis_finish {games: 1}',
      'games:analysis_finish {games: 10}',
    ]);
  });

  _testEvent(EventKind.analysisFinish, 'counts a game once, with both kinds of report', (
    tester,
  ) async {
    await tester.startCounted();
    final added = tester.library.add([
      for (var i = 0; i < 10; i++) readGame('[White "Player $i"]\n\n1. e4 *').game,
    ]);
    final games = [for (final (:id, isNew: _) in added) id];
    Future<void> analyse(Iterable<String> ids, ReportKind kind) async {
      tester.container().read(gameAnalyserProvider.notifier).analyse(ids, kind: kind);
      await tester.pump();
      await tester.pump();
      await tester.analyseEverything();
    }

    await analyse(games.take(9), ReportKind.quick);
    await analyse(games.take(9), ReportKind.deep);
    expect(await tester.takeTold(), ['games:analysis_finish {games: 1}']);
    await analyse(games.skip(9), ReportKind.quick);
    expect(await tester.takeTold(), ['games:analysis_finish {games: 10}']);
  });

  _testEvent(EventKind.analysisFinish, 'leaves out a deep report that was stopped', (tester) async {
    await tester.startCounted();
    await tester.openAt(gameLocation(tester.addOperaGame()));
    await tester.takeTold();
    for (final isStopped in [true, false]) {
      await tester.scrollTo(find.text('Make a deep report'), find.byType(Scrollable).last);
      await tester.tap(find.text('Make a deep report'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      if (isStopped) {
        await tester.tapAndSettle(find.text('Cancel'));
        expect(await tester.takeTold(), isEmpty);
      } else {
        await tester.analyseEverything();
        expect(await tester.takeTold(), ['games:analysis_finish {games: 1}']);
      }
    }
  });

  _testEvent(EventKind.analysisFinish, 'leaves out what was stopped or did not work', (
    tester,
  ) async {
    await tester.startCounted();
    final [(:id, isNew: _)] = tester.library.add([readGame(operaGame).game]);
    await tester.openAt(gameLocation(id));
    await tester.tap(find.text('Analyse'));
    await tester.pump();
    await tester.pump();
    await tester.tapAndSettle(find.text('Cancel'));
    await tester.tap(find.text('Analyse'));
    await tester.pump();
    await tester.pump();
    engine.die();
    await tester.pumpAndSettle();
    expect(await tester.takeTold(), [
      'app:area_use {area: games}',
      'error: EngineException, the engine: It ended unexpectedly',
      'app:action_fail {part: engine, problem: failed}',
    ]);
    // Now it has an analysis.
    await tester.tap(find.text('Try again'));
    await tester.pump();
    await tester.pump();
    await tester.analyseEverything();
    expect(await tester.takeTold(), [
      'games:analysis_finish {games: 1}',
      'games:report_open {is_own: false}',
    ]);
  });

  _testEvent(EventKind.reportOpen, 'says whether it is a game of the user', (tester) async {
    await tester.startCounted();
    final id = tester.addOperaGame();
    await tester.openAt(gameLocation(id));
    expect(await tester.takeTold(), [
      'app:area_use {area: games}',
      'games:report_open {is_own: false}',
    ]);
    // It is still the same report.
    tester.library.setSide(id, Side.black);
    await tester.pumpAndSettle();
    expect(await tester.takeTold(), isEmpty);
    await tester.openAt('/games');
    await tester.openAt(gameLocation(id));
    expect(await tester.takeTold(), ['games:report_open {is_own: true}']);
  });

  _testEvent(EventKind.practiceStart, 'goes with the mistakes that are tried again there', (
    tester,
  ) async {
    await tester.startCounted(screen: Screens.desktop);
    final id = tester.addOperaGame();
    tester.library.setSide(id, Side.black);
    await tester.openAt(gameLocation(id));
    await tester.takeTold();
    await tester.tapAndSettle(find.text('Practise 2 mistakes'));
    expect(await tester.takeTold(), ['games:practice_start']);
    await tester.tapMoves(['d8f6']);
    await tester.pressButton('Next');
    await tester.pressButton('Hint');
    await tester.pressButton('Show the answer');
    expect(await tester.takeTold(), [
      'training:exercise_finish {kind: mistake, is_solved: true, place: report}',
      'training:exercise_finish {kind: mistake, is_solved: false, place: report}',
    ]);
  });

  _testEvent(EventKind.itemRemove, 'and the button to undo it say what it was', (tester) async {
    await tester.startCounted(screen: Screens.desktop);
    Future<void> undo(String item) async {
      await tester.tapAndSettle(find.text('Undo'));
      expect(await tester.takeTold(), [
        'app:item_remove {item: $item}',
        'app:change_undo {item: $item}',
      ]);
    }

    tester.addOperaGame();
    web.pages['https://lichess.org/api/games/user/ada'] = lichessGame(id: 'aaaaaaaa');
    await tester.openAt('/games/players/lichess/ada');
    await tester.openAt('/games/other');
    await tester.takeTold();
    await tester.longPress(gamesOf('Paul Morphy'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Delete'));
    await undo('game');

    await tester.openAt('/games');
    await tester.tapAndSettle(find.byTooltip('More: Ada').first);
    await tester.tapAndSettle(find.text('Remove Ada'));
    await undo('player');

    tester
        .container()
        .read(trainingProvider.notifier)
        .addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3'));
    await tester.openAt('/training/openings');
    // Few moves are known here, so the list below them is in sight.
    tester.container().read(explorerProvider.notifier).open(Opening.gameOf('e4 e5 Nf3 Nc6 Bb5 a6'));
    await tester.pumpAndSettle();
    await tester.takeTold();
    final remove = find.byTooltip('Stop learning this line');
    await tester.ensureVisible(remove);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(remove);
    await undo('opening');
  });

  _testEvent(EventKind.changeUndo, 'is also counted for a decision about a puzzle', (tester) async {
    await tester.startCounted(screen: Screens.desktop);
    await tester.addOwnPuzzles(2);
    await tester.openAt('/training/games/own/other/puzzle?id=0');
    await tester.takeTold();
    await tester.pressKey(LogicalKeyboardKey.keyL);
    await tester.tapAndSettle(find.byTooltip('Undo'));
    expect(await tester.takeTold(), [
      'training:puzzle_decide {decision: leave_out}',
      'app:change_undo {item: own_puzzle}',
    ]);
    // After the last of them, the list has the button.
    await tester.pressKey(LogicalKeyboardKey.keyL);
    await tester.pressKey(LogicalKeyboardKey.keyL);
    await tester.tapAndSettle(find.text('Undo'));
    expect(await tester.takeTold(), [
      'training:puzzle_decide {decision: leave_out}',
      'training:puzzle_decide {decision: leave_out}',
      'app:change_undo {item: own_puzzle}',
    ]);
  });

  _testEvent(EventKind.puzzleDecide, 'says whether a puzzle was left out or brought back', (
    tester,
  ) async {
    await tester.startCounted(screen: Screens.desktop);
    await tester.addOwnPuzzles(2);
    await tester.openAt('/training/games/own/other/puzzle?id=0');
    await tester.takeTold();
    await tester.pressKey(LogicalKeyboardKey.keyL);
    await tester.openAt('/training/games/own/other/puzzle?show=leftOut&id=0');
    await tester.pressKey(LogicalKeyboardKey.keyL);
    expect(await tester.takeTold(), [
      'training:puzzle_decide {decision: leave_out}',
      'training:puzzle_decide {decision: review}',
    ]);
  });

  _testEvent(EventKind.gameStart, 'says who the opponent is, and how the game begins', (
    tester,
  ) async {
    await tester.startCounted(screen: Screens.tablet);
    for (final (opponent, words) in const <(Opponent, String)>[
      (MaiaOpponent(1500), 'maia, opponent_level: 1400-1799'),
      (MaiaOpponent(2600), 'maia, opponent_level: 2200+'),
      (CharacterOpponent(Character.comet, 600), 'comet, opponent_level: 0-999'),
      (ClassicOpponent(Classic.sargon, 3), 'sargon, opponent_level: 3'),
      (StockfishOpponent(8), 'stockfish, opponent_level: 8'),
    ]) {
      await tester.startGame(opponent);
      expect(
        await tester.takeTold(),
        contains('play:game_start {opponent: $words, start: ordinary, has_clock: false}'),
      );
    }
    await tester.startGame(const MaiaOpponent(1000), time: const TimeControl(10, 0));
    expect(await tester.takeTold(), [endsWith('start: ordinary, has_clock: true}')]);
    tester.play.close();

    await tester.openAt('/play');
    await tester.tapAndSettle(find.text('Stockfish'));
    await tester.tapAndSettle(find.text('Chess960'));
    await tester.tapAndSettle(startGameButton);
    expect(await tester.takeTold(), [endsWith('start: chess960, has_clock: false}')]);

    tester.container().read(playFromProvider)(
      positionFrom('6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1'),
      Side.white,
    );
    await tester.pumpAndSettle();
    await tester.tapAndSettle(startGameButton);
    expect(await tester.takeTold(), [endsWith('start: position, has_clock: false}')]);
  });

  _testEvent(EventKind.gameFinish, 'says how it ended, and about how long it was', (tester) async {
    await tester.startCounted();
    const opponent = MaiaOpponent(1500);
    const about = 'play:game_finish {opponent: maia, opponent_level: 1400-1799';

    await tester.startGame(opponent);
    maia.moves.addAll(['f7f6', 'g7g5']);
    await tester.playAndWait(['e2e4', 'd2d4', 'd1h5']);
    expect((await tester.takeTold()).last, '$about, result: won, moves: 0-9}');

    await tester.startGame(opponent);
    maia.moves.addAll(['g8f6', 'f6g8', 'g8f6', 'f6g8', 'g8f6']);
    await tester.playAndWait(['g1f3', 'f3g1', 'g1f3', 'f3g1', 'g1f3']);
    await tester.chooseFromMenu('Claim a draw');
    expect((await tester.takeTold()).last, '$about, result: drawn, moves: 10-29}');

    await tester.startGame(opponent);
    tester.play.resign();
    await tester.pumpAndSettle();
    expect((await tester.takeTold()).last, '$about, result: lost, moves: 0-9}');

    await tester.startGame(opponent);
    await tester.playAndWait(['e2e4']);
    await tester.takeTold();
    tester.play.close();
    expect(await tester.takeTold(), ['$about, result: unfinished, moves: 0-9}']);

    // Nothing was played.
    await tester.startGame(opponent);
    await tester.takeTold();
    tester.play.close();
    expect(await tester.takeTold(), isEmpty);
  });

  testWidgets('a game begins and ends once, whatever happens in it', (tester) async {
    await tester.startCounted();
    final container = tester.container();
    await container.read(pauseAtBlundersProvider.notifier).select(false);
    await container.read(playFeedbackProvider.notifier).select(false);
    await container.read(botsResignProvider.notifier).select(true);
    await tester.openAt('/play');
    Future<void> start() async {
      tester.play.start(
        const GameSetup(opponent: MaiaOpponent(1500), side: Side.white, timeControl: null),
        userName: 'Ada',
      );
      await tester.pumpAndSettle();
    }

    Future<void> judge(String score) async {
      engine
        ..report(14, ['$score pv a2a3'])
        ..finish();
      await tester.pumpAndSettle();
    }

    Future<List<String>> takeGames() async => [
      for (final event in await tester.takeTold())
        if (event.startsWith('play:')) event,
    ];
    const about = '{opponent: maia, opponent_level: 1400-1799';
    const begins = 'play:game_start $about, start: ordinary, has_clock: false}';

    await start();
    maia.moves.addAll(['a7a6', 'b7b6', 'c7c6']);
    for (final move in ['a2a3', 'b2b3']) {
      await judge('cp 1400');
      await tester.playAndWait([move]);
    }
    // It goes on from an earlier position, and then the opponent resigns.
    tester.play.playFrom(container.read(playProvider)!.line.moves[1].position, move('c2c3'));
    await tester.letOtherSideMove();
    await judge('cp 1400');
    await tester.tapMoves(['d2d3']);
    await judge('cp -1400');
    await tester.letOtherSideMove();
    expect(await takeGames(), [begins, 'play:game_finish $about, result: won, moves: 0-9}']);

    await start();
    unawaited(tester.play.offerDraw());
    await tester.pump();
    await judge('cp 300');
    await tester.letOtherSideMove();
    expect(await takeGames(), [begins, 'play:game_finish $about, result: drawn, moves: 0-9}']);
    tester.play.close();
    expect(await takeGames(), isEmpty);
  });

  _testEvent(EventKind.exerciseFinish, 'says the kind, and how hard a puzzle was', (tester) async {
    await tester.startCounted(
      screen: Screens.desktop,
      overrides: [
        puzzleSourceProvider.overrideWithValue(
          PuzzlesInMemory(() async => [shortPuzzle('1', rating: 1500)]),
        ),
      ],
    );
    Future<List<String>> open(String location) async {
      await tester.takeTold();
      await tester.openAt('/training/$location');
      await tester.letOtherSideMove();
      return tester.takeTold();
    }

    await open('puzzles');
    await tester.solve();
    expect(await tester.takeTold(), [
      'training:exercise_finish {kind: puzzle, is_solved: true, level: 1400-1799, '
          'place: training}',
    ]);

    tester.library.setSide(tester.addOperaGame(), Side.black);
    await open('mistakes');
    await tester.tapAndSettle(find.text('Hint'));
    await tester.tapAndSettle(find.text('Show the answer'));
    expect(await tester.takeTold(), [
      'training:exercise_finish {kind: mistake, is_solved: false, place: training}',
    ]);

    tester
        .container()
        .read(trainingProvider.notifier)
        .addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3'));
    await open('openings/repeat');
    // With help, it is no exercise yet.
    await tester.solve();
    expect(await tester.takeTold(), isEmpty);
    await tester.tapAndSettle(find.text('Now without help'));
    await tester.letOtherSideMove();
    await tester.solve();
    expect(await tester.takeTold(), [
      'training:exercise_finish {kind: opening, is_solved: true, place: training}',
    ]);

    await open('traps/legal');
    await tester.solve();
    await tester.tapAndSettle(find.text('Now without help'));
    await tester.letOtherSideMove();
    await tester.solve();
    expect(await tester.takeTold(), [
      'training:exercise_finish {kind: trap, is_solved: true, place: training}',
    ]);

    await tester.addOwnPuzzles(1);
    await open('own/other/puzzle?id=0');
    await tester.tapAndSettle(find.text('Hint'));
    await tester.tapAndSettle(find.text('Show the move'));
    expect(await tester.takeTold(), [
      'training:exercise_finish {kind: own_puzzle, is_solved: false, place: training}',
    ]);
  });

  _testEvent(EventKind.runFinish, 'says how far it went, and why it ended', (tester) async {
    await tester.startCounted(
      overrides: [
        puzzleSourceProvider.overrideWithValue(
          PuzzlesInMemory(() async => [for (var i = 0; i < 60; i++) shortPuzzle('$i')]),
        ),
      ],
    );
    Future<void> play(String move) async {
      await tester.tapMoves([move]);
      await tester.letOtherSideMove();
    }

    await tester.openAt('/training/streak');
    await tester.letOtherSideMove();
    await play('d1d8');
    expect(await tester.takeTold(), ['app:area_use {area: streak}']);
    await play('d1d7');
    expect(await tester.takeTold(), [
      'training:run_finish {kind: streak, score: 0-4, end: mistake}',
    ]);
    // It is not counted again when it is opened.
    await tester.openAt('/training');
    tester.container().invalidate(streakProvider);
    await tester.openAt('/training/streak');
    expect(await tester.takeTold(), isEmpty);

    await tester.openAt('/training/storm');
    await tester.letOtherSideMove();
    for (var i = 0; i < 6; i++) {
      await play('d1d8');
    }
    tester.container().read(stormProvider.notifier).stop();
    expect(await tester.takeTold(), [
      'app:area_use {area: storm}',
      'training:run_finish {kind: storm, score: 5-9, end: stopped}',
    ]);
  });

  _testEvent(EventKind.cycleFinish, 'comes after the last puzzle of a set', (tester) async {
    await tester.startCounted();
    final id = addSet(
      tester.container().read(databaseProvider),
      [shortPuzzle('a', rating: 900), shortPuzzle('b', rating: 1500)],
      cycles: [
        [3, 4],
      ],
      now: DateTime(2026),
    );
    tester.container().invalidate(woodpeckerProvider);
    await tester.openAt('/training/woodpecker/$id/train');
    await tester.letOtherSideMove();
    await tester.solve();
    await tester.letOtherSideMove();
    expect(await tester.takeTold(), [
      'app:area_use {area: woodpecker}',
      'training:exercise_finish {kind: woodpecker, is_solved: true, level: 0-999, place: training}',
    ]);
    await tester.tapAndSettle(find.text('Hint'));
    expect(await tester.takeTold(), [
      'training:exercise_finish {kind: woodpecker, is_solved: false, level: 1400-1799, '
          'place: training}',
      'training:cycle_finish {cycle: 2}',
    ]);
    // The rest of it is only to understand it.
    await tester.tapAndSettle(find.text('Show the move'));
    expect(await tester.takeTold(), isEmpty);
  });

  testWidgets('a puzzle that comes back is an exercise of its own kind, and counts once', (
    tester,
  ) async {
    await tester.startCounted();
    addSpacedSet(
      tester.container().read(databaseProvider),
      [shortPuzzle('a', rating: 900)],
      now: DateTime(2026),
      id: 'set',
    );
    tester.container().invalidate(spacedProvider);
    await tester.openAt('/training/spaced/set/train');
    await tester.letOtherSideMove();
    await tester.tapAndSettle(find.text('Hint'));
    expect(await tester.takeTold(), [
      'app:area_use {area: spaced}',
      'training:exercise_finish {kind: spaced, is_solved: false, level: 0-999, place: training}',
    ]);
    // The rest of it, and what comes once more, is only to understand it.
    await tester.solve();
    await tester.tapAndSettle(find.text('Next puzzle'));
    await tester.letOtherSideMove();
    await tester.solve();
    expect(await tester.takeTold(), isEmpty);
  });

  _testEvent(EventKind.openingLearn, 'says which way was found', (tester) async {
    await tester.startCounted();
    await tester.openAt('/training/openings');
    tester.container().read(explorerProvider.notifier).open(Opening.gameOf('e4 c5'));
    await tester.pumpAndSettle();
    await tester.takeTold();
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Black'));
    await tester.chooseFromMenu('Learn it as White');
    expect(await tester.takeTold(), [
      'training:opening_learn {way: button}',
      'training:opening_learn {way: menu}',
    ]);
  });

  _testEvent(EventKind.areaUse, 'knows a sheet with exercises', (tester) async {
    await tester.startCounted();
    tester.container().read(openSheetProvider)([(game: Game(), title: null)]);
    await tester.pumpAndSettle();
    expect(await tester.takeTold(), ['app:area_use {area: sheets}']);
  });

  const mate = 'r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR';

  _testEvent(EventKind.pictureRead, 'says how many boards there were', (tester) async {
    for (final (boards, number) in [
      (const <String>[], '0'),
      ([mate, mate], '2+'),
    ]) {
      final found = boards.map(Board.parseFen).toList();
      await tester.startCounted(overrides: [eyesThatSee(found)]);
      pictures.arrive(await pictureOf(tester, found));
      await tester.waitForPictures();
      expect(await tester.takeTold(), [
        'app:area_use {area: scan}',
        'scan:picture_read {boards: $number}',
      ]);
    }
  });

  _testEvent(EventKind.positionUse, 'says how much had to be corrected', (tester) async {
    final found = [Board.parseFen(mate)];
    await tester.startCounted(overrides: [eyesThatSee(found)]);
    pictures.arrive(await pictureOf(tester, found));
    await tester.waitForPictures();
    await tester.takeTold();
    Future<void> tapInView(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(finder);
    }

    // What was on a1 is on h8 then, which is no correction.
    await tapInView(find.text('Black at the bottom'));
    await tapInView(find.bySemanticsLabel('Remove pieces'));
    final board = tester.getRect(find.byType(EditorBoard));
    // The rook on a8 stands on h1 now, which is at the top left.
    await tester.tapAt(board.topLeft + Offset(board.width, board.width) / 16);
    await tester.pumpAndSettle();
    await tapInView(find.text('Share this position'));
    expect(await tester.takeTold(), ['scan:position_use {corrections: 1}']);

    await tester.tapAndSettle(find.text('Close'));
    await tapInView(find.widgetWithText(FilledButton, 'Open on the board'));
    expect(await tester.takeTold(), ['app:area_use {area: board}']);
  });

  _testEvent(EventKind.feedbackOpen, 'is followed by whether something was sent', (tester) async {
    await tester.startCounted();
    await tester.openFeedback();
    expect(await tester.takeTold(), ['settings:feedback_open']);
    await tester.enterText(find.byType(TextField).first, 'This is only for the maker.');
    await tester.enterText(find.byType(TextField).last, 'ada@example.org');
    await tester.pump();
    await tester.tapAndSettle(find.text('Send'));
    expect(web.sent, hasLength(1));
    expect(await tester.takeTold(), ['settings:feedback_send']);
  });

  _testEvent(EventKind.feedbackSend, 'does not need the dialog any more', (tester) async {
    await tester.startCounted();
    await tester.openFeedback();
    web.sending = Completer();
    await tester.enterText(find.byType(TextField).first, 'This takes a while.');
    await tester.pump();
    await tester.tapAndSettle(find.text('Send'));
    await tester.tapAndSettle(find.text('Cancel'));
    web.sending!.complete();
    await tester.pumpAndSettle();
    expect(await tester.takeTold(), ['settings:feedback_open', 'settings:feedback_send']);
  });

  test('every event has a test here', () => expect(_tested, EventKind.values.toSet()));

  test('knows the part of the app that a page belongs to', () {
    for (final (location, area) in [
      ('/', null),
      ('/play', null),
      ('/games', null),
      ('/training', null),
      ('/training/progress', null),
      ('/training/progress/themes', null),
      ('/training/progress/puzzles', Area.puzzles),
      ('/training/sets', null),
      ('/training/sets/new', null),
      ('/books', null),
      ('/books/1', null),
      ('/books/1/2', Area.books),
      ('/settings', null),
      ('/settings/board', null),
      ('/settings/engine/advanced', null),
      ('/board', Area.board),
      ('/board/editor', Area.board),
      ('/games/other', Area.games),
      ('/games/game/1', Area.games),
      ('/games/players/lichess/ada', Area.games),
      ('/games/players/lichess/ada/insights', Area.insights),
      ('/games/players/lichess/ada/plays', Area.games),
      ('/games/players/lichess/ada/insights/cause-tactic', Area.insights),
      ('/games/other/insights', Area.insights),
      ('/games/other/insights/cause-tactic', Area.insights),
      ('/games/insights', Area.insights),
      ('/games/insights/cause-tactic', Area.insights),
      ('/games/insights/games', Area.games),
      ('/games/insights/games/game/1', Area.games),
      ('/training/games/insights/plays', Area.games),
      ('/training/games/insights/ratings', Area.games),
      ('/training/games/insights/games/game/1', Area.games),
      ('/training/games/insights', Area.insights),
      ('/training/games/game/1', Area.games),
      ('/training/games/finding/cause-tactic', Area.insights),
      ('/training/games/mistakes', Area.mistakes),
      ('/training/games', null),
      ('/training/openings/repeat', Area.openings),
      ('/training/traps/legal', Area.traps),
      ('/training/games/own/other/puzzle', Area.ownPuzzles),
      ('/training/woodpecker/1/train', Area.woodpecker),
      ('/training/spaced/1/train', Area.spaced),
      ('/training/studies', Area.studies),
      ('/training/studies/1', Area.studies),
      ('/training/scan', Area.scan),
      ('/books/document/1', Area.documents),
      ('/books/diagrams', Area.documents),
    ]) {
      expect(UsageWatcher.areaAt(location), area, reason: location);
    }
  });
}
