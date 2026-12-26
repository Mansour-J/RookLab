import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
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

/// The puzzles from which the user trains now.
final puzzleSourceProvider = Provider<PuzzleSource>(
  (ref) => PuzzlesInMemory(() => ref.read(puzzlesProvider.future)),
);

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
