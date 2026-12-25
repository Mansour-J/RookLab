import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/engine/evaluation.dart';

/// What the engine thinks of one position of a game.
final class AnalysedPosition {
  const AnalysedPosition(this.score, [this.line = const []]);

  final Score score;

  /// The best moves for both sides from here. Empty if the game is over.
  final List<Move> line;
}

/// What the engine thinks of every position in the main line of a game, the first one included.
final class GameAnalysis {
  const GameAnalysis({required this.depth, required this.positions});

  /// How many half-moves the engine looked ahead.
  final int depth;

  final List<AnalysedPosition> positions;

  /// Understands what [write] writes. Throws a [FormatException] for anything else.
  factory GameAnalysis.read(String text) {
    if (jsonDecode(text) case {
      'version': 1,
      'depth': final int depth,
      'positions': final List<Object?> positions,
    }) {
      return GameAnalysis(depth: depth, positions: positions.map(_readPosition).toList());
    }
    throw FormatException('Not an analysis', text);
  }

  String write() => jsonEncode({
    'version': 1,
    'depth': depth,
    'positions': [
      for (final AnalysedPosition(:score, :line) in positions)
        [_writeScore(score), for (final move in line) move.uci].join(' '),
    ],
  });
}

/// A score takes one word: `35` in hundredths of a pawn, or `w3` if White mates in three.
String _writeScore(Score score) => switch (score) {
  PawnScore(:final centipawns) => '$centipawns',
  MateScore(:final winner, :final moves) => '${winner == Side.white ? 'w' : 'b'}$moves',
};

AnalysedPosition _readPosition(Object? text) {
  final [score, ...moves] = (text! as String).split(' ');
  return AnalysedPosition(
    switch (score[0]) {
      'w' => MateScore(Side.white, int.parse(score.substring(1))),
      'b' => MateScore(Side.black, int.parse(score.substring(1))),
      _ => PawnScore(int.parse(score)),
    },
    [for (final move in moves) Move.parse(move) ?? (throw FormatException('Not a move', move))],
  );
}
