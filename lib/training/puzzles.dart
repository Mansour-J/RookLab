import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/read_asset.dart';

/// What a puzzle is about. The names are those that Lichess uses, and those in the file.
enum PuzzleTheme {
  mateIn1,
  mateIn2,
  mateIn3,
  backRankMate,
  fork,
  pin,
  skewer,
  discoveredAttack,
  doubleCheck,
  deflection,
  attraction,
  hangingPiece,
  trappedPiece,
  sacrifice,
  defensiveMove,
  quietMove,
  promotion,
  opening,
  middlegame,
  endgame,
  rookEndgame,
  pawnEndgame,
}

/// A position from a real game in which one side has a strong line.
final class Puzzle {
  const Puzzle._(this.id, this.rating, this._fen, this._moves, this.themes);

  factory Puzzle.parse(String line) {
    final [id, rating, fen, moves, themes] = line.split(',');
    return Puzzle._(id, int.parse(rating), fen, moves, {
      for (final theme in themes.split(' ')) PuzzleTheme.values.byName(theme),
    });
  }

  /// The name of the puzzle on Lichess.
  final String id;

  /// How hard it is, on the scale of the players who solved it.
  final int rating;

  final String _fen;

  /// The first is the move of the other side that makes the rest possible.
  final String _moves;

  final Set<PuzzleTheme> themes;

  Exercise start() {
    final position = Chess.fromSetup(Setup.parseFen(_fen));
    return Exercise(
      position,
      line: [for (final uci in _moves.split(' ')) Move.parse(uci)!],
      side: position.turn.opposite,
      acceptsAnyMate: true,
    );
  }
}

/// The puzzles that come with the app, the easiest first.
final puzzlesProvider = FutureProvider<List<Puzzle>>((ref) async {
  final text = await readTrainingAsset('puzzles.csv');
  return [
    for (final line in text.split('\n'))
      if (line.isNotEmpty) Puzzle.parse(line),
  ];
});

/// Chooses a puzzle for someone with this [rating] that is not among those [done], and is about the
/// [theme] if there is one. Goes further away from the rating as long as there is none. When all are
/// done, any of them will do. Returns null if there are no puzzles about the theme at all.
Puzzle? choosePuzzle(
  List<Puzzle> puzzles, {
  required int rating,
  required Set<String> done,
  PuzzleTheme? theme,
  required math.Random random,
}) {
  final fitting = theme == null
      ? puzzles
      : [
          for (final puzzle in puzzles)
            if (puzzle.themes.contains(theme)) puzzle,
        ];
  if (fitting.isEmpty) return null;
  final open = [
    for (final puzzle in fitting)
      if (!done.contains(puzzle.id)) puzzle,
  ];
  final candidates = open.isEmpty ? fitting : open;
  for (var range = 75; ; range *= 2) {
    final near = [
      for (final puzzle in candidates)
        if ((puzzle.rating - rating).abs() <= range) puzzle,
    ];
    if (near.isNotEmpty) return near[random.nextInt(near.length)];
  }
}

/// Where everybody starts.
const initialPuzzleRating = 1000;

/// The rating after a puzzle, by the rules of Elo: the more surprising the result, the more it changes.
/// The first [puzzlesDone] change it more, so that it soon fits.
int puzzleRatingAfter({
  required int rating,
  required int puzzleRating,
  required bool isSolved,
  required int puzzlesDone,
}) {
  final expected = 1 / (1 + math.pow(10, (puzzleRating - rating) / 400));
  final step = switch (puzzlesDone) {
    < 10 => 120,
    < 30 => 50,
    _ => 24,
  };
  return (rating + step * ((isSolved ? 1 : 0) - expected)).round().clamp(100, 3200);
}
