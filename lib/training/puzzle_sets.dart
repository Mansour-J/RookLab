import 'dart:math' as math;

import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';

/// How many puzzles a set can have.
const setSizes = [25, 50, 100, 200, 500, 1000];

/// Nobody thinks about a puzzle for longer. Whoever was away must not spoil the average.
const longestTime = Duration(minutes: 15);

/// Which puzzles a set is made from.
final class PuzzleChoice {
  const PuzzleChoice({this.themes = const {}, required this.lowest, required this.highest});

  /// Each puzzle is about at least one of them. Empty if they are mixed.
  final Set<PuzzleTheme> themes;

  final int lowest;
  final int highest;

  @override
  bool operator ==(Object other) =>
      other is PuzzleChoice &&
      other.lowest == lowest &&
      other.highest == highest &&
      setEquals(other.themes, themes);

  @override
  int get hashCode => Object.hash(lowest, highest, Object.hashAllUnordered(themes));
}

/// Up to [count] puzzles for a new set, the easiest first. Those that are in no other set are taken first.
Future<List<Puzzle>> choosePuzzlesOfSet(
  Ref ref,
  PuzzleSource source,
  PuzzleChoice choice, {
  required int count,
  required math.Random random,
}) async {
  final database = ref.read(databaseProvider);
  final used = {...WoodpeckerTable(database).readNames(), ...SpacedTable(database).readNames()};
  final puzzles = <Puzzle>[];
  for (final except in [used, const <String>{}]) {
    if (puzzles.length == count) break;
    puzzles.addAll(
      await source.choose(
        lowest: choice.lowest,
        highest: choice.highest,
        count: count - puzzles.length,
        random: random,
        themes: choice.themes,
        except: {...except, for (final puzzle in puzzles) puzzle.id},
      ),
    );
  }
  return puzzles..sort((a, b) => a.rating.compareTo(b.rating));
}

/// The names of [themes] as they are stored, or null if there are none.
String? namesOf(Set<PuzzleTheme> themes) =>
    themes.isEmpty ? null : [for (final theme in _inOrder(themes)) theme.name].join(' ');

/// The other way round.
Set<PuzzleTheme> themesOf(String? names) {
  final known = PuzzleTheme.values.asNameMap();
  return {for (final name in names?.split(' ') ?? const <String>[]) ?known[name]};
}

/// As they are everywhere in the app, and not as they were chosen.
Iterable<PuzzleTheme> _inOrder(Set<PuzzleTheme> themes) =>
    PuzzleTheme.values.where(themes.contains);

/// How puzzles about a theme went.
typedef ThemeResult = ({PuzzleTheme theme, int solved, int count});

/// How it went with each theme, from the [results] of puzzles, those that went worst first.
List<ThemeResult> resultsByTheme(Iterable<({Puzzle puzzle, bool isSolved})> results) =>
    resultsOfThemes([
      for (final (:puzzle, :isSolved) in results) (themes: puzzle.themes, isSolved: isSolved),
    ]);

/// The same if only the themes of the puzzles are known.
List<ThemeResult> resultsOfThemes(
  Iterable<({Iterable<PuzzleTheme> themes, bool isSolved})> results,
) {
  final counts = <PuzzleTheme, ({int solved, int count})>{};
  for (final (:themes, :isSolved) in results) {
    for (final theme in themes) {
      final (:solved, :count) = counts[theme] ?? (solved: 0, count: 0);
      counts[theme] = (solved: solved + (isSolved ? 1 : 0), count: count + 1);
    }
  }
  return [
    for (final theme in _inOrder(counts.keys.toSet()))
      (theme: theme, solved: counts[theme]!.solved, count: counts[theme]!.count),
  ]..sort((a, b) {
    final byShare = (a.solved / a.count).compareTo(b.solved / b.count);
    return byShare != 0 ? byShare : b.count.compareTo(a.count);
  });
}
