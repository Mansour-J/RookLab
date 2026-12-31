import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/storage/puzzle_file.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/puzzle_source.dart';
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
    return Puzzle.of(
      id: id,
      rating: int.parse(rating),
      fen: fen,
      moves: moves,
      themes: themes.split(' '),
    );
  }

  /// Lichess has more [themes] than this app. The others are left out.
  factory Puzzle.of({
    required String id,
    required int rating,
    required String fen,
    required String moves,
    required Iterable<String> themes,
  }) => Puzzle._(id, rating, fen, moves, {for (final theme in themes) ?_themes[theme]});

  factory Puzzle.fromRow(PuzzleRow row) =>
      Puzzle.of(id: row.id, rating: row.rating, fen: row.fen, moves: row.moves, themes: row.themes);

  static final _themes = PuzzleTheme.values.asNameMap();

  /// The name of the puzzle on Lichess.
  final String id;

  /// How hard it is, on the scale of the players who solved it.
  final int rating;

  final String _fen;

  /// The first is the move of the other side that makes the rest possible.
  final String _moves;

  final Set<PuzzleTheme> themes;

  /// To store it.
  PuzzleRow get row => (
    id: id,
    rating: rating,
    fen: _fen,
    moves: _moves,
    themes: [for (final theme in themes) theme.name],
  );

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
Future<Puzzle?> choosePuzzle(
  PuzzleSource source, {
  required int rating,
  required Set<String> done,
  PuzzleTheme? theme,
  required math.Random random,
}) async {
  for (final except in [done, const <String>{}]) {
    for (var range = 75; range < 2 * _highestRating; range *= 2) {
      final found = await source.choose(
        lowest: rating - range,
        highest: rating + range,
        count: 1,
        random: random,
        themes: {?theme},
        except: except,
      );
      if (found.isNotEmpty) return found.single;
    }
  }
  return null;
}

/// No puzzle is as hard as this.
const _highestRating = 4000;

/// Where everybody starts.
const initialPuzzleRating = 1000;

/// How many puzzles it takes until the rating fits the user. Until then it moves in large steps.
const settlingPuzzles = 10;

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
    < settlingPuzzles => 120,
    < 30 => 50,
    _ => 24,
  };
  return (rating + step * ((isSolved ? 1 : 0) - expected)).round().clamp(100, 3200);
}
