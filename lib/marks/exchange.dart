import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/insights/tactics.dart';

// The bots have `Attackers.lossOn` for this. It takes everything that is pinned to a king or a queen out of the
// exchange, which is a good guess. A mark on the board says that it is so, and then a guess is not enough: a
// pinned piece still keeps a king away, a pin can end with the exchange, and what stands behind a pinned piece
// may be worth less than what it takes. So this plays the captures.

/// What the other side wins by taking the piece on [square], in pawns, if both sides go on there only for as
/// long as it pays. 0 if it cannot take, or had better not.
///
/// Pieces in [checkers] may give check without anything being done about it.
int gainOn(Board board, Square square, {SquareSet checkers = SquareSet.empty}) {
  final taker = board.sideAt(square)!.opposite;
  final value = valueOf(board.roleAt(square)!);
  final takers = board.attacksTo(square, taker).squares.toList()
    ..sort((a, b) => valueOf(board.roleAt(a)!) - valueOf(board.roleAt(b)!));
  var best = 0;
  for (final from in takers) {
    final net = _take(board, from, square, value, checkers);
    if (net == null) continue;
    best = math.max(best, net.gain);
    // The others are worth at least as much. They can only do better if this one was needed where it was, or by
    // a check from behind them, which is rare.
    if (!net.exposes) break;
  }
  return best;
}

/// What the side to move wins by taking a pawn in passing. 0 if it cannot, or had better not.
int gainInPassing(Position position) {
  final target = position.epSquareOf(EnPassantMode.legal);
  if (target == null) return 0;
  final side = position.turn;
  final board = position.board.removePieceAt(passedBy(target));
  final takers = pawnAttacks(side.opposite, target) & board.piecesOf(side, Role.pawn);
  return [for (final from in takers.squares) ?_take(board, from, target, 1, SquareSet.empty)?.gain]
      .fold(0, math.max);
}

/// Where the pawn is that has just passed [square].
Square passedBy(Square square) => square.xor(const Square(8));

/// Whether the piece on [from] is not lost if it goes to [to]. An even exchange is no loss.
bool isSafe(Board board, Square from, Square to) {
  final taken = board.roleAt(to);
  return gainOn(_move(board, from, to), to) <= (taken == null ? 0 : valueOf(taken));
}

/// Whether something could take back if the piece on [square] were taken. About [checkers], see [gainOn].
bool isProtected(Board board, Square square, {SquareSet checkers = SquareSet.empty}) {
  final side = board.sideAt(square)!;
  bool canTake(Board board) => board
      .attacksTo(square, side)
      .squares
      .any((from) => _isLegal(_move(board, from, square), square, side, checkers));
  // The king takes back only if nothing else can take it then. So it matters what is left after the capture.
  final taken = [
    for (final from in board.attacksTo(square, side.opposite).squares)
      if (_move(board, from, square) case final after
          when _isLegal(after, square, side.opposite, checkers))
        after,
  ];
  return taken.isEmpty ? canTake(board) : taken.every(canTake);
}

/// What is left of a [value] after taking it with the piece on [from], and whether that gives up something
/// behind this piece. Null if it is against the rules.
({int gain, bool exposes})? _take(
  Board board,
  Square from,
  Square square,
  int value,
  SquareSet checkers,
) {
  final side = board.sideAt(from)!;
  final after = _move(board, from, square);
  if (!_isLegal(after, square, side, checkers)) return null;
  final exposed = _exposed(board, after, from, side);
  final lost = [
    for (final target in [square, ...exposed]) gainOn(after, target, checkers: checkers),
  ].fold(0, math.max);
  // A pawn may have become a queen.
  final made = valueOf(after.roleAt(square)!) - valueOf(board.roleAt(from)!);
  return (gain: value + made - lost, exposes: exposed.isNotEmpty);
}

/// What can be taken from [side] only because its piece on [from] has left. The king is not among it: that is
/// up to the rules.
List<Square> _exposed(Board board, Board after, Square from, Side side) {
  final theirs = after.bySide(side.opposite) & slidersOf(after);
  final ours = after.bySide(side).diff(after.kings);
  return [
    for (final slider in (board.attacksTo(from, side.opposite) & theirs).squares)
      for (final target in (attacks(after.pieceAt(slider)!, slider, after.occupied) & ours).squares)
        if (between(slider, target).has(from)) target,
  ];
}

Board _move(Board board, Square from, Square to) {
  final piece = board.pieceAt(from)!;
  final isPromotion = piece.role == Role.pawn && SquareSet.backranks.has(to);
  return board
      .removePieceAt(from)
      .setPieceAt(to, isPromotion ? piece.copyWith(role: Role.queen) : piece);
}

/// Whether [side] may have moved to [to], as far as its king is concerned.
bool _isLegal(Board after, Square to, Side side, SquareSet checkers) {
  final king = after.kingOf(side);
  if (king == null) return true;
  final attackers = after.attacksTo(king, side.opposite);
  return (king == to ? attackers : attackers.diff(checkers)).isEmpty;
}
