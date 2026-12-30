import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/report_kind.dart';

/// How bad a move is, by how much of the winning chances it gives away.
///
/// The limits are those that Lichess uses. A pawn matters less when the game is decided already, so
/// they do not depend on pawns.
enum Judgement {
  inaccuracy(0.05, glyph: 6),
  mistake(0.10, glyph: 2),
  blunder(0.15, glyph: 4);

  const Judgement(this.minLoss, {required this.glyph});

  /// How much is lost at least, as a part of the [Score.winningChances].
  final double minLoss;

  /// The number in PGN.
  final int glyph;

  /// Null if the move is fine.
  static Judgement? of(double loss) =>
      values.reversed.where((judgement) => loss >= judgement.minLoss).firstOrNull;
}

/// A move of the main line, with what the engine thinks of it.
final class ReviewedMove {
  ReviewedMove(
    this.node, {
    required this.positionBefore,
    required this.before,
    required this.after,
    ReviewedMove? previous,
  }) : isMissedChance = _isMissedChance(node, before, after, previous);

  final MoveNode node;

  /// The position in which it was played.
  final Position positionBefore;

  /// What the engine thinks of that.
  final AnalysedPosition before;

  /// What the engine thinks of the position it led to.
  final AnalysedPosition after;

  /// Whether the other side had just gone wrong, and this move lets that pass.
  final bool isMissedChance;

  /// Whether the engine would have played it.
  bool get isBest => node.move == before.line.firstOrNull;

  /// How much of the winning chances the move gives away, from 0 to 1.
  double get loss => _lossOf(node, before, after);

  Judgement? get judgement => Judgement.of(loss);

  /// How much the move gives away in hundredths of a pawn. Whether a side is 10 or 20 pawns ahead makes
  /// no difference, and nor does a mate.
  int get centipawnLoss => isBest
      ? 0
      : math.max(0, (_centipawns(before.score) - _centipawns(after.score)) * _sign(node.side));

  /// From 0 to 100. This is how Lichess turns the loss into a number that people can make sense of.
  double get accuracy =>
      (103.1668100711649 * math.exp(-0.04354415386753951 * loss * 100) - 3.166924740191411 + 1)
          .clamp(0, 100);

  static double _lossOf(MoveNode node, AnalysedPosition before, AnalysedPosition after) {
    // One more move deep, the engine can think a little less of its own choice.
    if (node.move == before.line.firstOrNull) return 0;
    final change = before.score.winningChances - after.score.winningChances;
    return math.max(0, change * _sign(node.side));
  }

  static bool _isMissedChance(
    MoveNode node,
    AnalysedPosition before,
    AnalysedPosition after,
    ReviewedMove? previous,
  ) {
    final loss = _lossOf(node, before, after);
    if (loss < Judgement.inaccuracy.minLoss) return false;
    final hadMate = before.score is MateScore && (before.score as MateScore).winner == node.side;
    final wasGiven = (previous?.loss ?? 0) >= Judgement.mistake.minLoss;
    return hadMate || wasGiven && loss >= Judgement.mistake.minLoss;
  }
}

int _sign(Side side) => side == Side.white ? 1 : -1;

int _centipawns(Score score) => switch (score) {
  PawnScore(:final centipawns) => centipawns.clamp(-1000, 1000),
  MateScore(:final winner) => 1000 * _sign(winner),
};

/// How well one side played.
final class SideReport {
  SideReport._(this.moves, this.accuracy);

  final List<ReviewedMove> moves;

  /// From 0 to 100, or null if the side made no move.
  final double? accuracy;

  /// In hundredths of a pawn per move.
  late final int? averageLoss = moves.isEmpty
      ? null
      : (moves.fold(0, (sum, move) => sum + move.centipawnLoss) / moves.length).round();

  late final int bestMoves = moves.where((move) => move.isBest).length;

  late final int missedChances = moves.where((move) => move.isMissedChance).length;

  int count(Judgement judgement) => moves.where((move) => move.judgement == judgement).length;
}

/// What an analysis tells about a game.
final class GameReport {
  /// Throws an [ArgumentError] if [analysis] is about another game.
  factory GameReport(Game game, GameAnalysis analysis) {
    final line = game.toStart().toEnd().moves;
    final positions = analysis.positions;
    if (positions.length != line.length + 1) {
      throw ArgumentError.value(positions.length, 'analysis', 'for a game of ${line.length} moves');
    }
    final moves = <ReviewedMove>[];
    for (final (index, node) in line.indexed) {
      moves.add(
        ReviewedMove(
          node,
          positionBefore: moves.lastOrNull?.node.position ?? game.start.position,
          before: positions[index],
          after: positions[index + 1],
          previous: moves.lastOrNull,
        ),
      );
    }
    return GameReport._(
      kind: analysis.kind,
      limit: analysis.limit,
      start: positions.first,
      moves: moves,
      sides: {
        for (final side in Side.values)
          side: SideReport._([
            for (final move in moves)
              if (move.node.side == side) move,
          ], _accuracyOf(side, moves)),
      },
    );
  }

  GameReport._({
    required this.kind,
    required this.limit,
    required this.start,
    required this.moves,
    required this._sides,
  });

  final ReportKind kind;

  bool get isDeep => kind == ReportKind.deep;

  /// When the engine stopped thinking about each of the positions.
  final EngineLimit limit;

  /// What the engine thinks of the position before the first move.
  final AnalysedPosition start;

  /// All moves of the main line.
  final List<ReviewedMove> moves;

  final Map<Side, SideReport> _sides;

  SideReport operator [](Side side) => _sides[side]!;

  /// The mistakes and blunders, of one [side] or of both. An inaccuracy is not worth a second look.
  List<ReviewedMove> keyMoments([Side? side]) => [
    for (final move in moves)
      if (side == null || move.node.side == side)
        if ((move.judgement?.index ?? -1) >= Judgement.mistake.index) move,
  ];

  /// [game] with a sign behind each move that is not good, and the best moves as a variation on it.
  ///
  /// With [writeScores] the comments also have what the engine thinks of each position, in the way that
  /// Lichess and other programs understand.
  Game annotate(Game game, {bool writeScores = false}) {
    var next = const <MoveNode>[];
    for (final (index, review) in moves.indexed.toList().reversed) {
      final MoveNode(:position, :move, :san, :startingComments, :comments, :glyphs) = review.node;
      final judgement = review.judgement;
      final parent = index == 0 ? game.start : moves[index - 1].node;
      final variations = parent.children.skip(1).toList();
      final best = judgement == null ? null : _bestLine(review.positionBefore, review.before.line);
      next = [
        MoveNode(
          move: move,
          san: san,
          position: position,
          startingComments: startingComments,
          comments: writeScores
              ? review.node.commentsWith(evaluation: _written(review.after.score))
              : comments,
          glyphs: judgement == null
              ? glyphs
              : [judgement.glyph, ...glyphs.where((glyph) => glyph > 6)],
          children: List.unmodifiable(next),
        ),
        ...variations,
        if (best != null && variations.every((variation) => variation.move != best.move)) best,
      ];
    }
    return Game.from(game.start.withChildren(next), tags: game.tags);
  }

  /// How far the engine looked ahead in every position. With time or nodes nobody knows.
  int? get _depth => limit.time == null && limit.nodes == null ? limit.depth : null;

  /// Null after a checkmate, which says it all.
  PgnEvaluation? _written(Score score) => switch (score) {
    MateScore(moves: 0) => null,
    PawnScore(:final centipawns) => PgnEvaluation.pawns(pawns: centipawns / 100, depth: _depth),
    MateScore(:final winner, :final moves) => PgnEvaluation.mate(
      mate: winner == Side.white ? moves : -moves,
      depth: _depth,
    ),
  };

  /// Longer lines say more about the engine than about the game.
  static const _maxBestMoves = 8;

  static MoveNode? _bestLine(Position position, List<Move> line) {
    if (line.isEmpty) return null;
    final game = line.take(_maxBestMoves).fold(Game(position), (game, move) => game.play(move));
    return game.start.children.first;
  }
}

/// The accuracy of all moves of a side together.
///
/// As Lichess does it: moves count for more in the phases of the game in which much was going on, and a
/// few bad moves weigh more than they do in an average.
double? _accuracyOf(Side side, List<ReviewedMove> moves) {
  if (!moves.any((move) => move.node.side == side)) return null;

  final chances = [
    moves.first.before.score.winningChances * 100,
    for (final move in moves) move.after.score.winningChances * 100,
  ];
  final size = (moves.length ~/ 10).clamp(2, 8);
  var weights = 0.0;
  var weighted = 0.0;
  var inverse = 0.0;
  var count = 0;
  for (final (index, move) in moves.indexed) {
    if (move.node.side != side) continue;
    // The positions up to and including the one after the move, or the first ones of the game.
    final end = math.min(math.max(index + 2, size), chances.length);
    final weight = _deviation(chances.sublist(math.max(0, end - size), end)).clamp(0.5, 12.0);
    weights += weight;
    weighted += weight * move.accuracy;
    inverse += 1 / math.max(1, move.accuracy);
    count++;
  }
  return (weighted / weights + count / inverse) / 2;
}

double _deviation(List<double> values) {
  final mean = values.reduce((a, b) => a + b) / values.length;
  return math.sqrt(
    values.fold(0.0, (sum, value) => sum + (value - mean) * (value - mean)) / values.length,
  );
}
