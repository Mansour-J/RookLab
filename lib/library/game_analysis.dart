import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/report_kind.dart';

/// What the engine thinks of one position of a game.
final class AnalysedPosition {
  const AnalysedPosition(this.score, [this.line = const []]);

  final Score score;

  /// The best moves for both sides from here. Empty if the game is over.
  final List<Move> line;
}

/// What the engine thinks of every position in the main line of a game, the first one included.
final class GameAnalysis {
  const GameAnalysis({this.kind = ReportKind.quick, required this.limit, required this.positions});

  final ReportKind kind;

  /// When the engine stopped thinking about each of the positions.
  final EngineLimit limit;

  final List<AnalysedPosition> positions;

  /// Understands what [write] writes, and what it wrote up to version 1.8.0. Throws a [FormatException] for
  /// anything else.
  factory GameAnalysis.read(String text) => switch (jsonDecode(text)) {
    {'version': 1, 'depth': final int depth, 'positions': final List<Object?> positions} =>
      GameAnalysis(
        // Twenty was the most.
        kind: depth < 20 ? ReportKind.quick : ReportKind.deep,
        limit: EngineLimit(depth: depth),
        positions: positions.map(_readPosition).toList(),
      ),
    {
      'version': 2,
      'kind': final String kind,
      'limit': final String limit,
      'positions': final List<Object?> positions,
    } =>
      GameAnalysis(
        kind:
            ReportKind.values.asNameMap()[kind] ??
            (throw FormatException('Not a kind of report', kind)),
        limit: EngineLimit.read(limit),
        positions: positions.map(_readPosition).toList(),
      ),
    _ => throw FormatException('Not an analysis', text),
  };

  String write() => jsonEncode({
    'version': 2,
    'kind': kind.name,
    'limit': limit.write(),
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
