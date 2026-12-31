import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/puzzle_file.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/app.dart';
import '../support/downloads.dart';

void main() {
  Puzzle puzzle(String id, int rating, String themes) =>
      Puzzle.parse('$id,$rating,5rk1/7p/6PK/5P2/8/8/8/8 b - - 4 62,g8f8 g6g7,$themes');
  final source = PuzzlesInMemory(
    () async => [
      puzzle('a', 500, 'fork'),
      puzzle('b', 600, 'pin'),
      puzzle('c', 700, 'fork'),
      puzzle('d', 800, 'fork'),
    ],
  );

  Future<Set<String>> choose({
    int count = 9,
    Set<PuzzleTheme> themes = const {},
    Set<String> except = const {},
  }) async {
    final puzzles = await source.choose(
      lowest: 500,
      highest: 700,
      count: count,
      random: Random(1),
      themes: themes,
      except: except,
    );
    return {for (final puzzle in puzzles) puzzle.id};
  }

  test('chooses by rating, theme, and what was there before', () async {
    expect(await choose(), {'a', 'b', 'c'});
    expect(await choose(count: 2), hasLength(2));
    expect(await choose(themes: {PuzzleTheme.fork}), {'a', 'c'});
    expect(await choose(themes: {PuzzleTheme.fork, PuzzleTheme.pin}), {'a', 'b', 'c'});
    expect(await choose(themes: {PuzzleTheme.skewer}), isEmpty);
    expect(await choose(except: {'a', 'c'}), {'b'});
    expect(await choose(except: {'a', 'b', 'c'}), isEmpty);
    expect(await source.count(lowest: 500, highest: 700), 3);
    expect(await source.count(lowest: 500, highest: 700, themes: {PuzzleTheme.fork}), 2);
  });

  group('the collection that was chosen', () {
    late FakeDownloads downloads;
    late ProviderContainer container;
    PuzzleReader? read;

    Future<void> start({Set<Download> existing = const {}, String? chosen}) async {
      storePreferences({'training.puzzleCollection': ?chosen});
      addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
      downloads = FakeDownloads(existing);
      container = ProviderContainer(
        overrides: [
          preferencesProvider.overrideWithValue(await openPreferences()),
          downloadStoreProvider.overrideWithValue(downloads),
          puzzlesProvider.overrideWith((ref) async => [puzzle('app', 500, 'fork')]),
          puzzleReaderProvider.overrideWithValue((query) => read!(query)),
        ],
      );
      addTearDown(container.dispose);
    }

    Future<List<Puzzle>> choose([Set<PuzzleTheme> themes = const {}]) => container
        .read(puzzleSourceProvider)
        .choose(lowest: 0, highest: 3000, count: 9, random: Random(1), themes: themes);

    PuzzleRow row(String id, List<String> themes) => (
      id: id,
      rating: 1200,
      fen: '5rk1/7p/6PK/5P2/8/8/8/8 b - - 4 62',
      moves: 'g8f8 g6g7',
      themes: themes,
    );

    test('is used once it is there, and does without themes that it does not know', () async {
      await start(chosen: 'medium');
      expect(container.read(usedCollectionProvider), isNull);
      expect((await choose()).single.id, 'app');

      final queries = <PuzzleQuery>[];
      read = (query) async {
        queries.add(query);
        return [
          row('file', ['pin', 'someNewTheme', 'mate']),
        ];
      };
      container.read(downloadsProvider.notifier).start(Download.puzzles1m);
      downloads.finish(Download.puzzles1m);
      await pumpEventQueue();
      expect(container.read(usedCollectionProvider), Download.puzzles1m);
      final chosen = (await choose({PuzzleTheme.pin, PuzzleTheme.fork})).single;
      expect(chosen.id, 'file');
      expect(chosen.themes, {PuzzleTheme.pin});
      expect(queries.single.themes, {'pin', 'fork'});
      expect(queries.single.path, Download.puzzles1m.folder);

      // Whoever deletes it still has puzzles.
      await container.read(downloadsProvider.notifier).clear(Download.puzzles1m);
      expect((await choose()).single.id, 'app');
    });

    test('is replaced by that of the app if it cannot be read', () async {
      await start(existing: {Download.puzzlesAll}, chosen: 'all');
      final errors = <FlutterErrorDetails>[];
      final original = FlutterError.onError;
      FlutterError.onError = errors.add;
      addTearDown(() => FlutterError.onError = original);
      read = (query) async => choosePuzzles(query);
      expect((await choose()).single.id, 'app');
      expect(errors, hasLength(1));
      final source = container.read(puzzleSourceProvider);
      expect(await source.count(lowest: 0, highest: 3000), 1);
      expect(errors, hasLength(2));
    });

    test('is that of the app if nothing was chosen', () async {
      await start(existing: {Download.puzzles100k});
      expect(container.read(usedCollectionProvider), isNull);
      await container.read(puzzleCollectionProvider.notifier).select(Download.puzzles100k);
      expect(container.read(usedCollectionProvider), Download.puzzles100k);
    });
  });
}
