import 'package:dartchess/dartchess.dart';
import 'package:rooklab/insights/tactics.dart';
import 'package:rooklab/insights/topic.dart';

/// What the best move was after a mistake of the other side.
enum ChanceKind implements Topic {
  /// Something was taken on that square, but with the wrong piece.
  wrongPiece,

  /// To take what had just moved, for nothing.
  movedFree,

  /// To take what had just moved, although it could be recaptured.
  movedTraded,

  /// To take something else, although it could be recaptured.
  otherTraded,

  /// To take something else that nothing had protected before either.
  otherLoose,

  /// To take something that the mistake had stopped protecting.
  otherUnguarded,

  /// To go along the line that the mistake had opened.
  openedLine,

  /// To give mate, now or a few moves later.
  mate,

  check,

  /// To attack something.
  attack,

  /// Nothing of the kind. Such moves are hard to find.
  quiet;

  @override
  String get id => 'chance-$name';
}

/// Says where the chance was that [best] would have taken in [position], after [mistake] was played in
/// [before]. What was [played] instead is only given if it was not the best.
ChanceKind chanceKindOf({
  required Position before,
  required Move mistake,
  required Position position,
  required Move best,
  required bool isMate,
  Move? played,
}) {
  if (isMate) return ChanceKind.mate;
  if (best is! NormalMove || mistake is! NormalMove) return ChanceKind.quiet;
  final me = position.turn;
  final board = position.board;
  final next = position.playUnchecked(best);
  final target = best.to;
  final isCastling = board.sideAt(target) == me;
  if (next.board.occupied.size < board.occupied.size) {
    if (played is NormalMove && played != best && played.to == target) return ChanceKind.wrongPiece;
    final canRecapture = legalMovesTo(next, target).isNotEmpty;
    if (target == mistake.to) {
      return canRecapture ? ChanceKind.movedTraded : ChanceKind.movedFree;
    }
    if (_goesThrough(board, best, mistake.from)) return ChanceKind.openedLine;
    if (canRecapture) return ChanceKind.otherTraded;
    return before.board.attacksTo(target, me.opposite).isNotEmpty
        ? ChanceKind.otherUnguarded
        : ChanceKind.otherLoose;
  }
  if (next.isCheck) return ChanceKind.check;
  if (isCastling) return ChanceKind.quiet;
  final role = next.board.roleAt(target)!;
  final attacksSomething = next.board.bySide(me.opposite).squares.any((square) {
    final other = next.board.roleAt(square)!;
    return other != Role.pawn &&
        other != Role.king &&
        next.board.attacksTo(square, me).has(target) &&
        (valueOf(other) > valueOf(role) || next.board.attacksTo(square, me.opposite).isEmpty);
  });
  return attacksSomething ? ChanceKind.attack : ChanceKind.quiet;
}

bool _goesThrough(Board board, NormalMove move, Square square) =>
    slidersOf(board).has(move.from) && between(move.from, move.to).has(square);
