// Runs the real app on a real device:
//
//     flutter test integration_test -d windows
//
// The other tests put stand-ins in the place of the platform. This one checks what they cannot:
// that the app starts through `main`, that the pieces and the licences are in the build, that the engine and
// Maia can be downloaded and run, that the bots move, and that settings and the game reach the disk.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/bots/classics.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/features/board/saved_board.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/maia/maia_player.dart';
import 'package:rooklab/main.dart' as rooklab;
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzles.dart';

import '../test/support/app.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  // Not where the app has its own, which may be in use.
  late Directory folder;
  late DownloadStore downloads;
  setUpAll(() async {
    folder = Directory('${(await getApplicationSupportDirectory()).path}/test-downloads');
    downloads = DownloadStore(folder);
  });
  tearDownAll(() async {
    for (final download in Download.values) {
      await downloads.delete(download);
    }
    if (folder.existsSync()) await folder.delete();
  });
  final builtIn = {if (hasStockfish) Download.stockfish};

  testWidgets('the engine and Maia can be downloaded', (tester) async {
    // The puzzles are too large to be loaded every time, and are nothing special for the system.
    for (final download in Download.of(DownloadGroup.players).toSet().difference(builtIn)) {
      expect(downloads.find(download), isNull);
      expect(await downloads.fetch(download).last, downloads.sizeOf(download));
      expect(downloads.find(download), isNotNull);
    }
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('play some moves, choose a theme, and come back later', (tester) async {
    // Whoever runs this may use the app too, so their settings and their game are put back afterwards.
    final key = PreferenceKey.themeMode.storageKey;
    final preferences = await openPreferences();
    final originalTheme = preferences.getString(key);
    addTearDown(
      () => originalTheme == null
          ? preferences.remove(key)
          : preferences.setString(key, originalTheme),
    );
    final directory = await getApplicationSupportDirectory();
    final board = File('${directory.path}/board.json');
    final originalBoard = board.existsSync() ? board.readAsBytesSync() : null;
    if (originalBoard != null) board.deleteSync();
    addTearDown(
      () => originalBoard == null ? board.deleteSync() : board.writeAsBytesSync(originalBoard),
    );

    await rooklab.main();
    await tester.pumpAndSettle();
    final pieces = tester.container().read(pieceDesignProvider);
    expect(ChessgroundImages.instance.isAllLoaded(pieces.assets), isTrue);

    await tester.openBoard();
    await tester.tapMoves(['e2e4', 'e7e5']);
    await tester.dragMove('g1f3');
    expect(tester.currentMove, '♞f3');

    await tester.openScreen('Settings');
    // Not the dark one first. The app may be dark already, and then there is nothing to store.
    for (final (label, brightness) in [('Light', Brightness.light), ('Dark', Brightness.dark)]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(find.text(label))).brightness, brightness);
      expect((await openPreferences()).getString(key), label.toLowerCase());
      if (Platform.isWindows || Platform.isLinux) {
        final file = File('${directory.path}/shared_preferences.json');
        expect(file.readAsStringSync(), contains('"$key":"${label.toLowerCase()}"'));
      }
    }

    await tester.openBoard();
    expect(tester.currentMove, '♞f3');

    await tester.tapAndSettle(find.byTooltip(RegExp('^Previous move')));
    await tester.container().read(savedBoardProvider).flush();
    expect(board.readAsStringSync(), contains('1. e4 e5 2. Nf3'));
    await tester.pumpWidget(const SizedBox());
    await rooklab.main();
    await tester.pumpAndSettle();
    await tester.openBoard();
    expect(tester.currentMove, 'e5');
    expect(find.text('♞f3'), findsOneWidget);
  });

  testWidgets('Stockfish runs, and finds a mate', (tester) async {
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(await openPreferences()),
        downloadStoreProvider.overrideWithValue(downloads),
        builtInProvider.overrideWithValue(builtIn),
      ],
    );
    addTearDown(container.dispose);
    // Twice, because it has to be possible to start it again.
    for (var i = 0; i < 2; i++) {
      final watching = container.listen(engineProvider, (_, _) {});
      final engine = await container.read(engineProvider.future);
      final position = Chess.fromSetup(Setup.parseFen('6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1'));
      final evaluation = await engine
          .analyse(EngineTask(start: position, moves: [], position: position, lines: 2, depth: 8))
          .last;
      expect(evaluation.depth, 8);
      expect(evaluation.lines, hasLength(2));
      expect(evaluation.best.score, const MateScore(Side.white, 1));
      expect(evaluation.best.moves.single, Move.parse('d1d8'));
      watching.close();
      await container.pump();
    }
  });

  testWidgets('Maia moves', (tester) async {
    final choose = await loadMaia(downloads.find(Download.maia)!);
    // Maia plays by chance. But a strong player takes the queen so surely that no other move is left.
    final before = Chess.fromSetup(
      Setup.parseFen('rnb1kbnr/ppp1pppp/8/3q4/8/2N5/PPPP1PPP/R1BQKBNR b KQkq - 1 3'),
    );
    final positions = [before, before.play(Move.parse('d5e4')!)];
    expect(await choose(positions, rating: 2600), Move.parse('c3e4'));
    // And so does a bot that takes what it can get.
    expect(
      await choose(positions, rating: 2200, choose: Character.magnet.choose),
      Move.parse('c3e4'),
    );
  });

  testWidgets('the programs of the past move', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final ask = container.read(classicsProvider);
    for (final classic in Classic.values) {
      final move = await ask(classic, Chess.initial, [], level: classic.levels);
      expect(Chess.initial.isLegal(move), isTrue, reason: classic.title);
    }
  });

  testWidgets('Stockfish plays weaker when it has to', (tester) async {
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(await openPreferences()),
        downloadStoreProvider.overrideWithValue(downloads),
        builtInProvider.overrideWithValue(builtIn),
      ],
    );
    addTearDown(container.dispose);
    container.listen(engineProvider, (_, _) {});
    final engine = await container.read(engineProvider.future);
    for (final skill in [0, EngineTask.fullSkill]) {
      final move = await engine.choose(
        EngineTask(
          start: Chess.initial,
          moves: [],
          position: Chess.initial,
          lines: 1,
          depth: 5,
          time: const Duration(seconds: 1),
          skill: skill,
        ),
      );
      expect(Chess.initial.isLegal(move!), isTrue);
    }
  });

  testWidgets('analyses a game, and keeps it', (tester) async {
    // In a database of its own, next to the one of the app.
    final directory = await getApplicationSupportDirectory();
    final file = File('${directory.path}/test.db');
    if (file.existsSync()) file.deleteSync();
    Future<ProviderContainer> open() async => ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(await openPreferences()),
        downloadStoreProvider.overrideWithValue(downloads),
        builtInProvider.overrideWithValue(builtIn),
        databaseProvider.overrideWithValue(openDatabaseFile(file.path)),
        gameDepthProvider.overrideWithBuild((_, _) => 12),
      ],
    );
    Future<void> close(ProviderContainer container) async {
      final database = container.read(databaseProvider);
      container.dispose();
      database.close();
    }

    var container = await open();
    final [(:id, isNew: _)] = container.read(gameLibraryProvider.notifier).add([
      readGame('1. e4 e5 2. Bc4 Nc6 3. Qh5 Nf6 4. Qxf7# 1-0').game,
    ]);
    final states = StreamController<AnalyserState>();
    container
      ..listen(gameAnalyserProvider, (_, state) => states.add(state))
      ..read(gameAnalyserProvider.notifier).analyse([id]);
    // A busy emulator is slow. But if there is no progress at all, the engine hangs.
    await states.stream
        .timeout(const Duration(minutes: 1))
        .firstWhere((state) => state.waiting.isEmpty);
    await states.close();
    expect(container.read(gameAnalyserProvider).failed, isNull);
    await close(container);

    container = await open();
    final (:row, :game, :analysis) = container.read(gameLibraryProvider.notifier).read(id)!;
    expect(row.isAnalysed, isTrue);
    final report = GameReport(game, analysis!);
    expect(report.keyMoments(Side.black).last.node.san, 'Nf6');
    expect(report.moves.last.isBest, isTrue);
    await close(container);
    file.deleteSync();
  });

  testWidgets('saves everything in a backup, and restores it', (tester) async {
    final folder = Directory.systemTemp.createTempSync('rooklab-test');
    addTearDown(() => folder.deleteSync(recursive: true));
    final preferences = await openPreferences();
    ProviderContainer device(String name) {
      final database = openDatabaseFile('${folder.path}/$name.db');
      final container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(database),
          preferencesProvider.overrideWithValue(preferences),
        ],
      );
      addTearDown(database.close);
      addTearDown(container.dispose);
      return container;
    }

    final here = device('here');
    here.read(gameLibraryProvider.notifier).add([
      readGame('1. e4 e5 *').game,
      readGame('1. d4 d5 *').game,
    ]);
    final bytes = here.read(backupProvider).make();
    final there = device('there');
    expect(await there.read(backupProvider).restore(bytes), 2);
    expect(there.read(gameLibraryProvider), hasLength(2));
  });

  testWidgets('the training material is in the build', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(await container.read(puzzlesProvider.future), hasLength(12000));
    final book = await container.read(openingBookProvider.future);
    expect(book.nameOf(Opening.gameOf('e4 c5'))?.name, 'Sicilian Defense');
  });

  testWidgets('the build credits everybody whose work is in it', (tester) async {
    // This is the file behind the licence page.
    final file = await rootBundle.load('NOTICES.Z');
    final notices = utf8.decode(gzip.decode(file.buffer.asUint8List()));
    for (final name in [
      'rooklab',
      'chessground',
      'dartchess',
      'multistockfish_light',
      'Stockfish 19',
      'Maia-3',
      'Turochamp, Bernstein and Sargon, after Morlock',
      for (final design in PieceDesign.values) '${design.name.split('_').first} chess pieces',
      'ShareChess boards',
      'Atkinson Hyperlegible Next',
      'RookLab Figurines',
    ]) {
      expect(notices, contains('$name\n'));
    }
  });
}
