import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';

/// How good a position is, always seen from White's side.
sealed class Score {
  const Score();

  /// How likely White is to win, from 0 to 1, where a draw counts as half.
  double get winningChances;
}

/// An advantage in hundredths of a pawn.
final class PawnScore extends Score {
  const PawnScore(this.centipawns);

  final int centipawns;

  /// The curve that Lichess fitted to the results of games between people.
  @override
  double get winningChances => 1 / (1 + math.exp(-0.00368208 * centipawns));

  @override
  bool operator ==(Object other) => other is PawnScore && other.centipawns == centipawns;

  @override
  int get hashCode => centipawns.hashCode;

  @override
  String toString() => 'PawnScore($centipawns)';
}

/// A checkmate that cannot be prevented.
final class MateScore extends Score {
  const MateScore(this.winner, this.moves);

  final Side winner;

  /// How many moves the winner needs.
  final int moves;

  @override
  double get winningChances => winner == Side.white ? 1 : 0;

  @override
  bool operator ==(Object other) =>
      other is MateScore && other.winner == winner && other.moves == moves;

  @override
  int get hashCode => Object.hash(winner, moves);

  @override
  String toString() => 'MateScore(${winner.name}, $moves)';
}

/// How the engine expects the game to go on.
final class EngineLine {
  const EngineLine({required this.score, required this.moves});

  final Score score;

  /// Never empty.
  final List<Move> moves;
}

/// What the engine thinks of a position.
final class Evaluation {
  const Evaluation({required this.depth, required this.lines});

  /// How many half-moves the engine has looked ahead.
  final int depth;

  /// The best first. Never empty.
  final List<EngineLine> lines;

  EngineLine get best => lines.first;
}

/// A question for the engine.
final class EngineTask {
  EngineTask({
    required Position start,
    required Iterable<Move> moves,
    required Position position,
    required int lines,
    required int? depth,
    Duration? time,
    int skill = fullSkill,
  }) : this._(
         command: [
           'position fen ${start.fen}',
           if (moves.isNotEmpty) 'moves',
           for (final move in moves) move.uci,
         ].join(' '),
         position: position,
         lines: lines,
         depth: depth,
         time: time,
         skill: skill,
       );

  EngineTask._({
    required this.command,
    required this.position,
    required this.lines,
    required this.depth,
    required this.time,
    required this.skill,
  });

  /// The [skill] of an engine that does its best.
  static const fullSkill = 20;

  /// Tells the engine about the position, and how it came about. It has to know that to see when a
  /// position is repeated.
  final String command;

  /// Must have a legal move.
  final Position position;

  /// How many different moves to look at.
  final int lines;

  /// Where to stop, or null to go on until the engine is told to stop.
  final int? depth;

  /// When to stop, even if the [depth] is not reached yet.
  final Duration? time;

  /// From 0 to [fullSkill]. With less, the engine sometimes chooses a move that it knows is not the best.
  final int skill;

  /// How many lines the engine will report: there are no more than legal moves.
  late final expectedLines = math.min(
    lines,
    position.legalMoves.values.fold(0, (count, squares) => count + squares.size),
  );

  /// The same with another [depth].
  EngineTask to(int? depth) => EngineTask._(
    command: command,
    position: position,
    lines: lines,
    depth: depth,
    time: time,
    skill: skill,
  );

  @override
  bool operator ==(Object other) =>
      other is EngineTask &&
      other.command == command &&
      other.lines == lines &&
      other.depth == depth &&
      other.time == time &&
      other.skill == skill;

  @override
  int get hashCode => Object.hash(command, lines, depth, time, skill);
}
