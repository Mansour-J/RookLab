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
  /// [except]. Fewer if there are no more. With a [theme], all of them are about it.
  Future<List<Puzzle>> choose({
    required int lowest,
    required int highest,
    required int count,
    required math.Random random,
    PuzzleTheme? theme,
    Set<String> except = const {},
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
final puzzleSourceProvider = Provider<PuzzleSource>((ref) {
  final withApp = PuzzlesInMemory(() => ref.read(puzzlesProvider.future));
  final used = ref.watch(usedCollectionProvider);
  if (used == null) return withApp;
  return PuzzlesInFile(
    ref.watch(downloadedFileProvider(used))!.path,
    read: ref.watch(puzzleReaderProvider),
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
    PuzzleTheme? theme,
    Set<String> except = const {},
  }) async {
    final fitting = [
      for (final puzzle in await _read())
        if (puzzle.rating >= lowest &&
            puzzle.rating <= highest &&
            (theme == null || puzzle.themes.contains(theme)) &&
            !except.contains(puzzle.id))
          puzzle,
    ]..shuffle(random);
    return fitting.take(count).toList();
  }
}

typedef PuzzleReader = Future<List<PuzzleRow>> Function(PuzzleQuery query);

/// Reads in the background, because a slow disk would hold up the app. Tests do it at once.
final puzzleReaderProvider = Provider<PuzzleReader>(
  (ref) =>
      (query) => Isolate.run(() => choosePuzzles(query)),
);

/// Puzzles that were downloaded.
class PuzzlesInFile implements PuzzleSource {
  const PuzzlesInFile(this._path, {required this._read, required this._otherwise});

  final String _path;
  final PuzzleReader _read;

  /// Takes over if the file cannot be read.
  final PuzzleSource _otherwise;

  @override
  Future<List<Puzzle>> choose({
    required int lowest,
    required int highest,
    required int count,
    required math.Random random,
    PuzzleTheme? theme,
    Set<String> except = const {},
  }) async {
    try {
      final rows = await _read((
        path: _path,
        lowest: lowest,
        highest: highest,
        count: count,
        seed: random.nextInt(1 << 32),
        theme: theme?.name,
        except: except,
      ));
      return [
        for (final (:id, :rating, :fen, :moves, :themes) in rows)
          Puzzle.of(id: id, rating: rating, fen: fen, moves: moves, themes: themes),
      ];
    } on Object catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while reading puzzles that were downloaded');
      return _otherwise.choose(
        lowest: lowest,
        highest: highest,
        count: count,
        random: random,
        theme: theme,
        except: except,
      );
    }
  }
}
