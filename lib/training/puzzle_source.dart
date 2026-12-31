import 'dart:isolate';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/puzzle_file.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:rooklab/storage/setting.dart';
import 'package:rooklab/training/puzzles.dart';

/// A collection of puzzles. It may be far too large to be read at once.
abstract interface class PuzzleSource {
  /// Up to [count] different puzzles rated from [lowest] to [highest], in no particular order, and none of
  /// [except]. Fewer if there are no more. With [themes], each is about at least one of them.
  Future<List<Puzzle>> choose({
    required int lowest,
    required int highest,
    required int count,
    required math.Random random,
    Set<PuzzleTheme> themes = const {},
    Set<String> except = const {},
  });

  /// How many puzzles there are to choose from.
  Future<int> count({
    required int lowest,
    required int highest,
    Set<PuzzleTheme> themes = const {},
  });
}

/// The collection that the user has chosen, or null for the one that comes with the app.
final puzzleCollectionProvider = SettingProvider<Download?>(
  () => Setting(
    PreferenceKey.puzzleCollection,
    choices: const {
      'app': null,
      'small': Download.puzzles100k,
      'medium': Download.puzzles1m,
      'all': Download.puzzlesAll,
    },
    fallback: null,
  ),
);

/// The collection that is used now: that of the user, as long as it is on the device.
final usedCollectionProvider = Provider<Download?>((ref) {
  final chosen = ref.watch(puzzleCollectionProvider);
  if (chosen == null || ref.watch(downloadedFileProvider(chosen)) == null) return null;
  return chosen;
});

/// The puzzles from which the user trains now.
final puzzleSourceProvider = Provider<PuzzleSource>(
  (ref) => ref.watch(puzzlesOfProvider(ref.watch(usedCollectionProvider))),
);

/// The puzzles of a collection, or those that come with the app if it is null or not on the device.
final puzzlesOfProvider = Provider.family<PuzzleSource, Download?>((ref, collection) {
  final withApp = PuzzlesInMemory(() => ref.read(puzzlesProvider.future));
  final file = collection == null ? null : ref.watch(downloadedFileProvider(collection));
  if (file == null) return withApp;
  return PuzzlesInFile(
    file.path,
    read: ref.watch(puzzleReaderProvider),
    count: ref.watch(puzzleCounterProvider),
    otherwise: withApp,
  );
});

/// The puzzles that come with the app.
class PuzzlesInMemory implements PuzzleSource {
  const PuzzlesInMemory(this._read);

  final Future<List<Puzzle>> Function() _read;

  @override
  Future<List<Puzzle>> choose({
    required int lowest,
    required int highest,
    required int count,
    required math.Random random,
    Set<PuzzleTheme> themes = const {},
    Set<String> except = const {},
  }) async {
    final fitting = [
      for (final puzzle in await _read())
        if (_fits(puzzle, lowest, highest, themes) && !except.contains(puzzle.id)) puzzle,
    ]..shuffle(random);
    return fitting.take(count).toList();
  }

  @override
  Future<int> count({
    required int lowest,
    required int highest,
    Set<PuzzleTheme> themes = const {},
  }) async => (await _read()).where((puzzle) => _fits(puzzle, lowest, highest, themes)).length;

  static bool _fits(Puzzle puzzle, int lowest, int highest, Set<PuzzleTheme> themes) =>
      puzzle.rating >= lowest &&
      puzzle.rating <= highest &&
      (themes.isEmpty || themes.any(puzzle.themes.contains));
}

typedef PuzzleReader = Future<List<PuzzleRow>> Function(PuzzleQuery query);

/// Reads in the background, because a slow disk would hold up the app. Tests do it at once.
final puzzleReaderProvider = Provider<PuzzleReader>(
  (ref) =>
      (query) => Isolate.run(() => choosePuzzles(query)),
);

typedef PuzzleCounter = Future<int> Function(PuzzleQuery query);

final puzzleCounterProvider = Provider<PuzzleCounter>(
  (ref) =>
      (query) => Isolate.run(() => countPuzzles(query)),
);

/// Puzzles that were downloaded.
class PuzzlesInFile implements PuzzleSource {
  const PuzzlesInFile(
    this._path, {
    required this._read,
    required this._count,
    required this._otherwise,
  });

  final String _path;
  final PuzzleReader _read;
  final PuzzleCounter _count;

  /// Takes over if the file cannot be read.
  final PuzzleSource _otherwise;

  @override
  Future<List<Puzzle>> choose({
    required int lowest,
    required int highest,
    required int count,
    required math.Random random,
    Set<PuzzleTheme> themes = const {},
    Set<String> except = const {},
  }) async {
    try {
      final rows = await _read((
        path: _path,
        lowest: lowest,
        highest: highest,
        count: count,
        seed: random.nextInt(1 << 32),
        themes: {for (final theme in themes) theme.name},
        except: except,
      ));
      return [for (final row in rows) Puzzle.fromRow(row)];
    } on Object catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while reading puzzles that were downloaded');
      return _otherwise.choose(
        lowest: lowest,
        highest: highest,
        count: count,
        random: random,
        themes: themes,
        except: except,
      );
    }
  }

  @override
  Future<int> count({
    required int lowest,
    required int highest,
    Set<PuzzleTheme> themes = const {},
  }) async {
    try {
      return await _count((
        path: _path,
        lowest: lowest,
        highest: highest,
        count: 0,
        seed: 0,
        themes: {for (final theme in themes) theme.name},
        except: const {},
      ));
    } on Object catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while counting puzzles that were downloaded');
      return _otherwise.count(lowest: lowest, highest: highest, themes: themes);
    }
  }
}
