import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/training/puzzle_sets.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';

/// How it goes with each theme.
final class ThemeProgress {
  ThemeProgress(Iterable<({Iterable<PuzzleTheme> themes, bool isSolved})> tries)
    : _results = resultsOfThemes(tries),
      _share = tries.isEmpty ? 0 : tries.where((it) => it.isSolved).length / tries.length;

  final List<ThemeResult> _results;

  /// The part of all puzzles that was solved, from 0 to 1.
  final double _share;

  /// With fewer tries, chance decides.
  static const enough = 5;

  /// More than this is no help to begin with.
  static const _weakest = 3;
  static const _strongest = 4;

  static double _shareOf(ThemeResult it) => it.solved / it.count;

  /// Those with [enough] tries, those that go worst first.
  late final List<ThemeResult> tried = [
    for (final result in _results)
      if (result.count >= enough) result,
  ];

  /// All others, those with the most tries first. Also those that the user has never met.
  late final List<ThemeResult> hardlyTried = [
    for (final result in _results)
      if (result.count < enough) result,
    for (final theme in PuzzleTheme.values)
      if (_results.every((it) => it.theme != theme)) (theme: theme, solved: 0, count: 0),
  ]..sort((a, b) => b.count.compareTo(a.count));

  /// What the user should train, the weakest first.
  late final List<ThemeResult> weakest = [
    for (final result in tried.take(_weakest))
      if (result.solved < result.count) result,
  ];

  /// What goes at least as well as everything together, the best first.
  late final List<PuzzleTheme> strongest = [
    for (final result in [...tried]..sort(_byStrength))
      if (!weakest.contains(result) && _shareOf(result) >= _share) result.theme,
  ].take(_strongest).toList();

  static int _byStrength(ThemeResult a, ThemeResult b) {
    final byShare = _shareOf(b).compareTo(_shareOf(a));
    return byShare != 0 ? byShare : b.count.compareTo(a.count);
  }
}

/// How the puzzles with a rating went. Those of sets come again and again, so their sets say how they go.
final themeProgressProvider = Provider.autoDispose<ThemeProgress>((ref) {
  final (:puzzles, :themes) = ref.watch(
    trainingProvider.select((state) => (puzzles: state.puzzles, themes: state.themes)),
  );
  // Those that were done before their themes were stored came with the app.
  final all = puzzles.every((it) => themes.containsKey(it.item))
      ? const <Puzzle>[]
      : ref.watch(puzzlesProvider).value ?? const <Puzzle>[];
  final byName = {for (final puzzle in all) puzzle.id: puzzle};
  return ThemeProgress([
    for (final attempt in puzzles)
      (
        themes: switch (themes[attempt.item]) {
          final names? => themesOf(names),
          null => byName[attempt.item]?.themes ?? const {},
        },
        isSolved: attempt.isSolved,
      ),
  ]);
});
