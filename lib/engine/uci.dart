import 'package:dartchess/dartchess.dart';
import 'package:rooklab/engine/evaluation.dart';

/// One line of a search, as reported by an engine that speaks
/// [UCI](https://www.chessprogramming.org/UCI).
typedef UciInfo = ({int depth, int rank, EngineLine line});

/// Reads what the engine says while it thinks about a position with [turn] to move.
///
/// Returns null for everything that is not a complete line with an exact score, such as `info string`
/// and scores that are only an upper or lower bound.
UciInfo? readInfo(String text, Side turn) {
  final words = text.split(' ');
  if (words.first != 'info') return null;

  int? depth;
  var rank = 1;
  Score? score;
  for (var i = 1; i < words.length - 1; i++) {
    switch (words[i]) {
      case 'string' || 'lowerbound' || 'upperbound':
        return null;
      case 'depth':
        depth = int.tryParse(words[++i]);
      case 'multipv':
        rank = int.tryParse(words[++i]) ?? 1;
      case 'score':
        if (i + 2 >= words.length) return null;
        final value = int.tryParse(words[i + 2]);
        if (value == null) return null;
        score = switch (words[i + 1]) {
          'cp' => PawnScore(turn == Side.white ? value : -value),
          'mate' => MateScore(value > 0 ? turn : turn.opposite, value.abs()),
          _ => null,
        };
        i += 2;
      case 'pv':
        final moves = [for (final word in words.skip(i + 1)) ?Move.parse(word)];
        if (depth == null || score == null || moves.isEmpty) return null;
        return (depth: depth, rank: rank, line: EngineLine(score: score, moves: moves));
    }
  }
  return null;
}
