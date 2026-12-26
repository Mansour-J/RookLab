import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/own_puzzles/puzzle_finder.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/app.dart' show storePreferences;
import '../support/downloads.dart';
import '../support/engine.dart';
import '../support/own_puzzles.dart';

void main() {
  late Database database;
  late ProviderContainer container;
  late FakeDownloads downloads;
  FakeEngine? fake;

  /// Starts the app, with the games that are there from before.
  Future<void> start({bool hasEngine = true}) async {
    fake = null;
    downloads = FakeDownloads({if (hasEngine) Download.stockfish});
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        preferencesProvider.overrideWithValue(await openPreferences()),
        downloadStoreProvider.overrideWithValue(downloads),
        engineConnectorProvider.overrideWithValue(() async => fake = FakeEngine()),
      ],
    )..listen(puzzleFinderProvider, (_, _) {});
    addTearDown(container.dispose);
    await pumpEventQueue();
  }

  setUp(() async {
    storePreferences({});
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
    database = prepareDatabase(sqlite3.openInMemory());
    addTearDown(database.close);
    await start();
  });

  GameLibrary library() => container.read(gameLibraryProvider.notifier);
  PuzzleFinder finder() => container.read(puzzleFinderProvider.notifier);
  FinderState state() => container.read(puzzleFinderProvider);
  List<Object> puzzles() => container.read(ownPuzzlesProvider);
  Set<(String, String)> searched() => OwnPuzzleTable(database).readSearched();

  /// A game of the user that has been analysed some time ago.
  Future<String> addAnalysed([String black = 'Bob']) async {
    final game = missedMateGame(black: black);
    final [(:id, isNew: _)] = library().add([game]);
    library()
      ..setSide(id, Side.white)
      ..setAnalysis(id, game, missedMateAnalysis());
    await pumpEventQueue();
    return id;
  }

  Future<void> answer() async {
    fake!.findMissedMate();
    await pumpEventQueue();
  }

  test('searches earlier games only when the user wants it, and each once', () async {
    final id = await addAnalysed();
    expect(state().isRunning, isFalse);
    expect(state().open, {id});
    expect(fake, isNull);

    finder().start();
    await pumpEventQueue();
    expect((state().isRunning, state().done, state().total), (true, 0, 1));
    expect(fake!.go, 'go depth 18');
    await answer();
    expect(fake!.go, 'go depth 20');
    expect(puzzles(), isEmpty);
    await answer();
    final puzzle = container.read(ownPuzzlesProvider).single;
    expect(puzzle.best.san, 'Ra8#');
    expect(puzzle.played.san, 'Kf2');
    expect(puzzle.status, PuzzleStatus.ready);
    expect(state().isRunning, isFalse);
    expect(state().open, isEmpty);
    expect(fake!.isClosed, isTrue);

    await start();
    expect(state().open, isEmpty);
    expect(fake, isNull);
    // From now on it does the rest by itself.
    await addAnalysed('Cid');
    expect(state().isRunning, isTrue);
  });

  test('goes on where it was when the app is started again', () async {
    await addAnalysed('1');
    await addAnalysed('2');
    finder().start();
    await pumpEventQueue();
    await answer();
    await answer();
    expect((state().done, state().total), (1, 2));
    container.dispose();
    await start();
    expect(state().isRunning, isTrue);
    expect(state().total, 1);
    await answer();
    await answer();
    expect(searched(), hasLength(2));
  });

  test('searches a game by itself after it was analysed', () async {
    final game = missedMateGame();
    final [(:id, isNew: _)] = library().add([game]);
    library().setSide(id, Side.white);
    container.read(gameAnalyserProvider.notifier).analyse([id]);
    await pumpEventQueue();
    for (final line in ['cp 900 pv a1a7', 'cp -900 pv c7c6', 'mate 1 pv a1a8']) {
      expect(state().isRunning, isFalse);
      fake!
        ..report(16, [line])
        ..finish();
      await pumpEventQueue();
    }
    expect(state().isRunning, isTrue);
    await answer();
    await answer();
    expect(puzzles(), hasLength(1));
  });

  test('lets an analysis go first, and does not use half an answer', () async {
    await addAnalysed();
    finder().start();
    await pumpEventQueue();
    final [(:id, isNew: _)] = library().add([missedMateGame(black: 'Later')]);
    container.read(gameAnalyserProvider.notifier).analyse([id]);
    await pumpEventQueue();
    expect(state().isRunning, isFalse);
    expect(fake!.go, 'go depth 16');
    container.read(gameAnalyserProvider.notifier).cancel(id);
    await pumpEventQueue();
    expect(state().isRunning, isTrue);
    expect(searched(), isEmpty);
    await answer();
    await answer();
    expect(puzzles(), hasLength(1));
  });

  test('stops when the user says so, and does not begin again', () async {
    final id = await addAnalysed();
    finder().start();
    await pumpEventQueue();
    finder().stop();
    await pumpEventQueue();
    expect(state().isRunning, isFalse);
    expect(state().open, {id});
    expect(fake!.isClosed, isTrue);
    await start();
    expect(fake, isNull);
  });

  test('forgets a game that is deleted on the way', () async {
    final id = await addAnalysed();
    finder().start();
    await pumpEventQueue();
    library().delete(id);
    await pumpEventQueue();
    await answer();
    expect(state().isRunning, isFalse);
    expect(puzzles(), isEmpty);
    expect(searched(), isEmpty);
  });

  test('says when the engine breaks down, and tries again only when asked', () async {
    await addAnalysed();
    finder().start();
    await pumpEventQueue();
    fake!.die();
    await pumpEventQueue();
    expect(state().hasFailed, isTrue);
    expect(state().isRunning, isFalse);
    finder().start();
    await pumpEventQueue();
    expect(state().hasFailed, isFalse);
    await answer();
    await answer();
    expect(puzzles(), hasLength(1));
  });

  test('asks a new engine when the settings change', () async {
    await addAnalysed();
    finder().start();
    await pumpEventQueue();
    final first = fake;
    await container.read(enginePowerProvider.notifier).select(EnginePower.low);
    await pumpEventQueue();
    expect(fake, isNot(first));
    await answer();
    await answer();
    expect(puzzles(), hasLength(1));
  });

  test('never asks for the engine by itself, but does when the user wants puzzles', () async {
    await container.read(findsPuzzlesProvider.notifier).select(true);
    container.dispose();
    await start(hasEngine: false);
    await addAnalysed();
    expect(container.read(wantedDownloadsProvider), isEmpty);
    expect(state().isRunning, isFalse);

    for (var i = 0; i < 2; i++) {
      finder().start();
      await pumpEventQueue();
      expect(container.read(wantedDownloadsProvider), {Download.stockfish});
      container.read(wantedDownloadsProvider.notifier).refuse({Download.stockfish});
      await pumpEventQueue();
      expect(state().isRunning, isFalse);
      expect(state().hasFailed, isFalse);
      expect(container.read(wantedDownloadsProvider), isEmpty);
    }

    finder().start();
    await pumpEventQueue();
    container.read(downloadsProvider.notifier).start(Download.stockfish);
    downloads.finish(Download.stockfish);
    await pumpEventQueue();
    await answer();
    await answer();
    expect(puzzles(), hasLength(1));
  });
}
