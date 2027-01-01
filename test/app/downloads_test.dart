import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/training/puzzle_source.dart';

import '../support/app.dart';
import '../support/downloads.dart';

void main() {
  final popup = find.byType(AlertDialog);
  Finder inPopup(String text) => find.descendant(of: popup, matching: find.text(text));

  Future<void> turnEngineOn(WidgetTester tester) async {
    await tester.container().read(engineIsOnProvider.notifier).select(true);
    await tester.pumpAndSettle();
  }

  testWidgets('nothing is asked before something is needed', (tester) async {
    final downloads = FakeDownloads();
    await tester.startApp(downloads: downloads);
    for (final screen in ['Play', 'Games', 'Settings']) {
      await tester.openScreen(screen);
      expect(popup, findsNothing, reason: screen);
    }
    await tester.openBoard();
    expect(popup, findsNothing);
    expect(downloads.running, isEmpty);
  });

  testWidgets('the engine on the board asks, shows how far it is, and starts', (tester) async {
    final downloads = FakeDownloads();
    await tester.startApp(downloads: downloads);
    await turnEngineOn(tester);
    expect(inPopup('Download Stockfish'), findsOneWidget);
    expect(downloads.running, isEmpty);

    await tester.tapAndSettle(inPopup('Download'));
    expect(downloads.running, {Download.stockfish});
    downloads.receive(Download.stockfish, FakeDownloads.size ~/ 2);
    await tester.pumpAndSettle();
    expect(inPopup('40 of 80 MB'), findsOneWidget);
    downloads.receive(Download.stockfish, FakeDownloads.size);
    await tester.pump();
    await tester.pump();
    expect(inPopup('Checking and unpacking'), findsOneWidget);

    downloads.finish(Download.stockfish);
    await tester.pumpAndSettle();
    expect(popup, findsNothing);
    expect(engine.isSearching, isTrue);
    // Nor will the next popup ask for it.
    expect(tester.container().read(wantedDownloadsProvider), isEmpty);
  });

  testWidgets('an old problem is forgotten when the user is asked again', (tester) async {
    final downloads = FakeDownloads();
    await tester.startApp(downloads: downloads);
    const problem = 'The internet cannot be reached. Check the connection and try again.';
    Future<void> fail(Download download) async {
      expect(inPopup(problem), findsNothing);
      await tester.tapAndSettle(inPopup('Download'));
      downloads.fail(download, DownloadProblem.notConnected);
      await tester.pumpAndSettle();
      expect(inPopup(problem), findsOneWidget);
      await tester.tapAndSettle(inPopup('Not now'));
    }

    await turnEngineOn(tester);
    await fail(Download.stockfish);
    await tester.tapAndSettle(find.text('Download'));
    await fail(Download.stockfish);

    // Here a part of the app asks that does not wait for the download.
    await tester.container().read(playFeedbackProvider.notifier).select(false);
    await tester.openScreen('Play');
    final start = startGameButton;
    for (var i = 0; i < 2; i++) {
      await tester.ensureVisible(start);
      await tester.tapAndSettle(start);
      await fail(Download.maia);
    }
  });

  testWidgets('whoever says no can still change their mind', (tester) async {
    await tester.startApp(downloads: FakeDownloads());
    await turnEngineOn(tester);
    await tester.tapAndSettle(inPopup('Not now'));
    expect(popup, findsNothing);
    expect(find.text('This needs Stockfish, which is not downloaded yet.'), findsOneWidget);

    // Moving on is no reason to ask again.
    await tester.tapMoves(['e2e4', 'e7e5']);
    expect(popup, findsNothing);

    await tester.tapAndSettle(find.text('Download'));
    expect(popup, findsOneWidget);
  });

  testWidgets('it goes on in the background, and says so if that fails', (tester) async {
    final downloads = FakeDownloads();
    await tester.startApp(downloads: downloads);
    await turnEngineOn(tester);
    await tester.tapAndSettle(inPopup('Download'));
    await tester.tapAndSettle(inPopup('Continue in the background'));
    expect(popup, findsNothing);
    await tester.tapMoves(['e2e4']);

    downloads.fail(Download.stockfish, DownloadProblem.notConnected);
    await tester.pumpAndSettle();
    expect(
      inPopup('The internet cannot be reached. Check the connection and try again.'),
      findsOneWidget,
    );
    await tester.tapAndSettle(inPopup('Try again'));
    await tester.tapAndSettle(inPopup('Continue in the background'));
    downloads.finish(Download.stockfish);
    await tester.pumpAndSettle();
    expect(engine.position, contains('e2e4'));
  });

  testWidgets('a download can be cancelled', (tester) async {
    final downloads = FakeDownloads();
    await tester.startApp(downloads: downloads);
    await turnEngineOn(tester);
    await tester.tapAndSettle(inPopup('Download'));
    await tester.tapAndSettle(inPopup('Cancel'));
    expect(popup, findsNothing);
    expect(downloads.running, isEmpty);
    expect(find.text('This needs Stockfish, which is not downloaded yet.'), findsOneWidget);
  });

  testWidgets('a game against Maia waits for what it needs', (tester) async {
    final downloads = FakeDownloads();
    await tester.startApp(downloads: downloads);
    await tester.openScreen('Play');
    final start = startGameButton;
    await tester.ensureVisible(start);
    await tester.tapAndSettle(start);
    // Stockfish judges the moves of the user.
    expect(inPopup('Maia'), findsOneWidget);
    expect(inPopup('Stockfish'), findsOneWidget);
    await tester.tapAndSettle(inPopup('Not now'));
    expect(tester.container().read(playProvider), isNull);

    await tester.tapAndSettle(start);
    await tester.tapAndSettle(inPopup('Download'));
    downloads.finish(Download.maia);
    await tester.pumpAndSettle();
    expect(popup, findsOneWidget);
    downloads.finish(Download.stockfish);
    await tester.pumpAndSettle();
    expect(popup, findsNothing);
    expect(tester.container().read(playProvider), isNotNull);
    // Maia may have the first move, and takes a moment for it.
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  });

  testWidgets('a character needs Maia, and a program of the past needs nothing', (tester) async {
    await tester.startApp(downloads: FakeDownloads());
    await tester.container().read(playFeedbackProvider.notifier).select(false);
    await tester.openScreen('Play');
    await tester.tapAndSettle(find.text('Bots'));
    final start = startGameButton;
    await tester.tapAndSettle(start);
    expect(inPopup('Download Maia'), findsOneWidget);
    await tester.tapAndSettle(inPopup('Not now'));

    await tester.tapAndSettle(find.text('Sargon'));
    await tester.tapAndSettle(start);
    expect(popup, findsNothing);
    expect(tester.container().read(playProvider), isNotNull);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
  });

  testWidgets('analysing a game asks too', (tester) async {
    await tester.startApp(downloads: FakeDownloads());
    final container = tester.container();
    final [(:id, isNew: _)] = container.read(gameLibraryProvider.notifier).add([
      readGame('1. e4 e5 *').game,
    ]);
    container
      ..listen(gameAnalyserProvider, (_, _) {})
      ..read(gameAnalyserProvider.notifier).analyse([id]);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(inPopup('Not now'));
    expect(container.read(gameAnalyserProvider).failed, id);
    expect(popup, findsNothing);

    // Also when something else was refused before.
    await turnEngineOn(tester);
    await tester.tapAndSettle(inPopup('Not now'));
    container.read(gameAnalyserProvider.notifier).analyse([id]);
    await tester.pumpAndSettle();
    expect(popup, findsOneWidget);
  });

  testWidgets('games that are no longer analysed say why, until that has changed', (tester) async {
    final downloads = FakeDownloads();
    await tester.startApp(screen: Screens.desktop, downloads: downloads);
    final library = tester.container().read(gameLibraryProvider.notifier);
    for (final (:id, isNew: _) in library.add([
      for (final name in ['Bob', 'Cleo', 'Dan'])
        readGame('[White "Ada"]\n[Black "$name"]\n\n1. e4 e5 1-0').game,
    ])) {
      library.setSide(id, Side.white);
    }
    const missing = 'This needs Stockfish, which is not downloaded yet.';
    const broken = 'The engine stopped working, so the analysis is not complete.';
    for (final page in ['/games/other', '/games/insights']) {
      await tester.openAt(page);
      expect(find.textContaining(missing), findsNothing);
      await tester.tapAndSettle(find.text('Analyse'));
      await tester.tapAndSettle(inPopup('Not now'));
      expect(find.textContaining(missing), findsOneWidget);
      expect(find.text('3 games not analysed'), findsOneWidget);

      tester.container().read(downloadsProvider.notifier).start(Download.stockfish);
      downloads.finish(Download.stockfish);
      await tester.pumpAndSettle();
      expect(find.textContaining(missing), findsNothing);
      expect(find.textContaining(broken), findsNothing);

      await tester.tap(find.text('Analyse'));
      await tester.pump();
      await tester.pump();
      engine.die();
      await tester.pumpAndSettle();
      expect(find.textContaining(broken), findsOneWidget);
      await tester.tap(find.text('Analyse'));
      await tester.pump();
      await tester.pump();
      expect(find.textContaining(broken), findsNothing);
      tester.container().read(gameAnalyserProvider.notifier)
        ..cancel(library.state[0].id)
        ..cancel(library.state[1].id)
        ..cancel(library.state[2].id);
      await tester.pumpAndSettle();
      await tester.container().read(downloadsProvider.notifier).clear(Download.stockfish);
      await tester.pumpAndSettle();
    }
  });

  testWidgets('the settings download, cancel and delete', (tester) async {
    final downloads = FakeDownloads();
    await tester.startApp(downloads: downloads);
    await tester.openAt('/settings/downloads');
    Future<void> tapOn(String tooltip) async {
      await tester.scrollUntilVisible(
        find.byTooltip(tooltip),
        200,
        scrollable: find.byType(Scrollable).last,
      );
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.byTooltip(tooltip));
    }

    await tapOn('Download Maia');
    expect(downloads.running, {Download.maia});
    await tapOn('Cancel the download of Maia');
    expect(downloads.running, isEmpty);
    await tapOn('Download Maia');
    downloads.finish(Download.maia);
    await tester.pumpAndSettle();
    expect(find.text('Downloaded · 80 MB'), findsOneWidget);
    await tapOn('Delete Maia');
    expect(downloads.existing, isEmpty);
    expect(find.byTooltip('Download Maia'), findsOneWidget);
    expect(popup, findsNothing);
  });

  testWidgets('the engine stops before it is deleted', (tester) async {
    final downloads = FakeDownloads({Download.stockfish});
    await tester.startApp(downloads: downloads);
    await turnEngineOn(tester);
    expect(popup, findsNothing);
    expect(engine.isClosed, isFalse);
    await tester.openScreen('Settings');
    await tester.container().read(downloadsProvider.notifier).clear(Download.stockfish);
    expect(engine.isClosed, isTrue);
    await tester.pumpAndSettle();
    expect(popup, findsNothing);
    // It is needed again there.
    await tester.openBoard();
    expect(popup, findsOneWidget);
  });

  testWidgets('an engine that is a part of the app is no download', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.openAt('/settings/downloads');
    expect(find.text('Puzzle databases'), findsOneWidget);
    expect(find.text('Engine and bots'), findsNothing);
  });

  group('puzzle databases', () {
    Future<FakeDownloads> open(WidgetTester tester, {Set<Download> existing = const {}}) async {
      final downloads = FakeDownloads(existing);
      await tester.startApp(screen: Screens.desktop, downloads: downloads);
      await tester.openAt('/training/puzzles');
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(downloads.running, isEmpty);
      await tester.tapAndSettle(find.text('All themes'));
      await tester.tapAndSettle(find.text('Where the puzzles come from'));
      return downloads;
    }

    Download? used(WidgetTester tester) => tester.container().read(usedCollectionProvider);

    testWidgets('are downloaded on request, and then used', (tester) async {
      final downloads = await open(tester);
      expect(find.text('12,000 puzzles from Lichess (CC0)'), findsOneWidget);
      expect(find.textContaining('6,217,718 puzzles from Lichess (CC0)'), findsOneWidget);
      expect(find.textContaining('Download 80 MB, takes 160 MB'), findsNWidgets(3));
      await tester.tapAndSettle(find.byTooltip('Download Lichess 100K'));
      expect(downloads.running, {Download.puzzles100k});
      expect(used(tester), isNull);
      downloads.finish(Download.puzzles100k);
      await tester.pumpAndSettle();
      expect(used(tester), Download.puzzles100k);
      expect(find.textContaining('Takes 160 MB'), findsOneWidget);

      await tester.tapAndSettle(find.text('With the app'));
      expect(used(tester), isNull);
      await tester.tapAndSettle(find.text('Lichess 100K'));
      expect(used(tester), Download.puzzles100k);
      await tester.tapAndSettle(find.byTooltip('Delete Lichess 100K'));
      expect(used(tester), isNull);
      expect(downloads.existing, isEmpty);
    });

    testWidgets('say what went wrong, and can be tried again', (tester) async {
      final downloads = await open(tester);
      await tester.tapAndSettle(find.byTooltip('Download Lichess 6M'));
      downloads.fail(Download.puzzlesAll, DownloadProblem.noRoom);
      await tester.pumpAndSettle();
      expect(find.textContaining('There is not enough room'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Download Lichess 6M'));
      await tester.tapAndSettle(find.byTooltip('Cancel the download of Lichess 6M'));
      expect(downloads.running, isEmpty);
    });

    testWidgets('say that the app was closed in the middle', (tester) async {
      final downloads = await open(tester);
      downloads.cutOff.add(Download.puzzlesAll);
      tester.container().invalidate(downloadsProvider);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('RookLab was closed before everything had arrived'),
        findsOneWidget,
      );
      await tester.tapAndSettle(find.byTooltip('Download Lichess 6M'));
      expect(find.textContaining('RookLab was closed'), findsNothing);
      expect(downloads.running, {Download.puzzlesAll});
    });

    testWidgets('can be brought up to date', (tester) async {
      final downloads = await open(tester);
      await tester.container().read(puzzleCollectionProvider.notifier).select(Download.puzzles1m);
      downloads.older.add(Download.puzzles1m);
      tester.container().invalidate(downloadsProvider);
      await tester.pumpAndSettle();
      expect(find.textContaining('There is a newer version'), findsOneWidget);
      expect(used(tester), Download.puzzles1m);
      await tester.tapAndSettle(find.byTooltip('Update Lichess 1M'));
      expect(used(tester), Download.puzzles1m);
      downloads.finish(Download.puzzles1m);
      await tester.pumpAndSettle();
      expect(find.byTooltip('Update Lichess 1M'), findsNothing);
      expect(used(tester), Download.puzzles1m);
    });
  });
}
