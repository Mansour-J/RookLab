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
  const Mark(this.kind, this.square, {this.from, this.to, this.count});

  final MarkKind kind;
  final Square square;

  /// The move or the line that it is about, if there is one.
  final Square? from;
  final Square? to;

  /// How many safe squares it has. Only for [MarkKind.mobility].
  final int? count;
}
