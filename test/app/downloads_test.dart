import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';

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
    final start = find.widgetWithText(FilledButton, 'Play');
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

  testWidgets('the settings download, cancel and delete', (tester) async {
    final downloads = FakeDownloads();
    await tester.startApp(downloads: downloads);
    await tester.openScreen('Settings');
    Future<void> tapOn(String tooltip) async {
      await tester.scrollUntilVisible(
        find.byTooltip(tooltip),
        200,
        scrollable: find.byType(Scrollable).first,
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

  testWidgets('without something to download, the settings do not mention it', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.openScreen('Settings');
    expect(find.text('Downloads'), findsNothing);
  });
}
