import 'package:dartchess/dartchess.dart';

/// What can be pointed out on the board.
enum MarkKind {
  undefended,
  mateThreat,
  discoveredAttack,

  /// The only one that needs the engine.
  bestMove,

  pin,
  kingInReach,
  unsupported,
  backwardPawn,
  isolatedPawn,
  passedPawn,
  mobility,
  trapped;

  /// What the other side can do.
  static const threats = [undefended, mateThreat, discoveredAttack, bestMove];

  /// What only the side that has just moved can do. All others are about the pieces of both sides.
  static const againstSideToMove = {mateThreat, bestMove};

  /// What makes a position good or bad.
  static const keyElements = [
    pin,
    kingInReach,
    unsupported,
    backwardPawn,
    isolatedPawn,
    passedPawn,
    mobility,
    trapped,
  ];
}

/// Something to point out about the piece on [square].
final class Mark {
  const Mark(this.kind, this.square, {this.move, this.line, this.count});

  final MarkKind kind;
  final Square square;

  /// What gives mate. Only for [MarkKind.mateThreat].
  final NormalMove? move;

  /// From the piece that acts through this one, to what is behind it. Only for a pin and a discovered attack.
  final ({Square from, Square to})? line;

  /// How many safe squares it has. Only for [MarkKind.mobility].
  final int? count;
}
