import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/piece_count.dart';

/// How good a position is, always seen from White's side.
sealed class Score {
  const Score();

  /// How likely White is to win, from 0 to 1, where a draw counts as half.
  double get winningChances;

  /// The side that can force a win, if the engine knows that for certain.
  Side? get winner;
}

/// An advantage in hundredths of a pawn.
final class PawnScore extends Score {
  const PawnScore(this.centipawns);

  final int centipawns;

  /// From here on it is no estimate. Stockfish reports a win that it finds in a tablebase as 200 pawns, less
  /// a hundredth for each half-move until then, and what it estimates stays far below.
  static const _certain = 15000;

  /// The curve that Lichess fitted to the results of games between people.
  @override
  double get winningChances => 1 / (1 + math.exp(-0.00368208 * centipawns));

  @override
  Side? get winner => centipawns.abs() < _certain
      ? null
      : centipawns > 0
      ? Side.white
      : Side.black;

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

  @override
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
  /// For what plays or helps in a game. Whatever the user chooses for analysis changes nothing here.
  EngineTask({
    required Position start,
    required Iterable<Move> moves,
    required Position position,
    required int lines,
    required int? depth,
    Duration? time,
    int skill = fullSkill,
  }) : this._(
         start: start,
         moves: moves.toList(),
         position: position,
         lines: lines,
         limit: EngineLimit(depth: depth, time: time),
         skill: skill,
         usesTables: false,
       );

  /// To find out the truth about a position. Only this looks into tablebases, if it [usesTables].
  EngineTask.analysis(
    EngineLimit limit, {
    required Position start,
    required Iterable<Move> moves,
    required Position position,
    required int lines,
    bool usesTables = true,
  }) : this._(
         start: start,
         moves: moves.toList(),
         position: position,
         lines: lines,
         limit: limit,
         skill: fullSkill,
         usesTables: usesTables,
       );

  EngineTask._({
    required this._start,
    required this._moves,
    required this.position,
    required this.lines,
    required this.limit,
    required this.skill,
    required this.usesTables,
  });

  /// The [skill] of an engine that does its best.
  static const fullSkill = 20;

  final Position _start;
  final List<Move> _moves;

  /// Tells the engine about the position, and how it came about. It has to know that to see when a
  /// position is repeated.
  late final String command = _commandWith(_moves);

  /// The same for an engine that does not know Chess960. There the king goes two squares to castle, and not
  /// to the rook.
  late final String ordinaryCommand = () {
    final moves = <Move>[];
    var position = _start;
    for (final move in _moves) {
      moves.add(_ordinary(position, position.normalizeMove(move)));
      position = position.play(move);
    }
    return _commandWith(moves);
  }();

  String _commandWith(List<Move> moves) => [
    'position fen ${_start.fen}',
    if (moves.isNotEmpty) 'moves',
    for (final move in moves) move.uci,
  ].join(' ');

  /// Whether no engine may get it. See [PieceCount.hasTooManyPieces].
  bool get isImpossible => _start.hasTooManyPieces;

  static Move _ordinary(Position position, Move move) {
    if (move is! NormalMove || position.board.roleAt(move.from) != Role.king) return move;
    if (position.board.sideAt(move.to) != position.turn) return move;
    final file = move.to.file > move.from.file ? File.g : File.c;
    return NormalMove(from: move.from, to: Square.fromCoords(file, move.from.rank));
  }

  /// Must have a legal move.
  final Position position;

  /// How many different moves to look at.
  final int lines;

  final EngineLimit limit;

  /// From 0 to [fullSkill]. With less, the engine sometimes chooses a move that it knows is not the best.
  final int skill;

  /// Whether tablebases may answer it, if there are any.
  final bool usesTables;

  /// From how many moves the engine can choose. A pawn that promotes has one, whatever it becomes.
  late final int choices = position.legalMoves.values.fold(
    0,
    (count, squares) => count + squares.size,
  );

  /// How many lines the engine will report: there are no more than legal moves.
  late final expectedLines = math.min(lines, choices);

  /// The same with another [limit].
  EngineTask to(EngineLimit limit) => EngineTask._(
    start: _start,
    moves: _moves,
    position: position,
    lines: lines,
    limit: limit,
    skill: skill,
    usesTables: usesTables,
  );

  @override
  bool operator ==(Object other) =>
      other is EngineTask &&
      other.command == command &&
      other.lines == lines &&
      other.limit == limit &&
      other.skill == skill &&
      other.usesTables == usesTables;

  @override
  int get hashCode => Object.hash(command, lines, limit, skill, usesTables);
}
