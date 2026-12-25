import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/insights/tactics.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/library/game_report.dart';

/// Why a move was a mistake, as the best answer shows.
enum MistakeCause implements Topic {
  /// It lost something for nothing.
  freePiece,

  /// It allowed a check, a capture or a double attack.
  tactic,

  /// It allowed a mate.
  mate,

  /// Nothing happens at once, but the position got worse.
  position;

  @override
  String get id => 'cause-$name';
}

/// Where the answer to a mistake hit.
enum Blow implements Topic {
  /// The piece that had just moved, and nothing protected it.
  movedFree,

  /// The piece that had just moved. It could be recaptured, but that was not enough.
  movedTraded,

  /// Another piece. It could be recaptured, but that was not enough.
  otherTraded,

  /// Another piece that was attacked already, and that nothing protected.
  otherLoose,

  /// Another piece that the move had stopped protecting.
  otherUnguarded,

  /// Something behind the piece that moved away.
  openedLine,

  /// The king, without taking anything.
  check;

  @override
  String get id => 'blow-$name';
}

/// A quiet move that attacks something.
typedef Threat = ({
  Square square,
  Role role,

  /// Whether the piece has nowhere to go, and nothing else helps either.
  bool isTrapped,

  /// Whether the mistake took the last good square from it.
  bool isBlockedByMistake,
});

/// What the other side can do after a mistake.
final class Punishment {
  const Punishment(
    this.cause, {
    this.isExchange = false,
    this.blow,
    this.tactic,
    this.targets = const [],
    this.threat,
  });

  /// Reads it from the answer that the engine found.
  factory Punishment.of(ReviewedMove mistake) {
    final MoveNode(:side, :position, :move) = mistake.node;
    final isMate = switch (mistake.after.score) {
      MateScore(:final winner) => winner != side,
      PawnScore() => false,
    };
    final answer = mistake.after.line.firstOrNull;
    if (answer is! NormalMove || move is! NormalMove) {
      return Punishment(isMate ? MistakeCause.mate : MistakeCause.position);
    }

    final board = position.board;
    final next = position.playUnchecked(answer);
    final found = tacticOf(position, answer);
    final isTaken = next.board.bySide(side).size < board.bySide(side).size;
    // Whoever takes a piece of the same value first loses nothing when that is taken in turn.
    final gained = mistake.positionBefore.board.roleAt(move.to);
    final isExchange =
        isTaken &&
        answer.to == move.to &&
        gained != null &&
        mistake.positionBefore.board.sideAt(move.to) != side &&
        valueOf(gained) >= valueOf(board.roleAt(move.to)!);
    final isCapture = isTaken && !isExchange;
    final canRecapture = legalMovesTo(next, answer.to).isNotEmpty;
    final threat = isTaken || next.isCheck
        ? null
        : _threatOf(mistake.positionBefore, move, position, answer, next);
    final cause = switch (null) {
      _ when isMate => MistakeCause.mate,
      _ when isCapture && !canRecapture => MistakeCause.freePiece,
      _ when isCapture || next.isCheck || found != null || (threat?.isTrapped ?? false) =>
        MistakeCause.tactic,
      _ => MistakeCause.position,
    };
    return Punishment(
      cause,
      isExchange: isExchange,
      blow: isMate
          ? null
          : _blowOf(
              mistake.positionBefore.board,
              move,
              board,
              answer,
              isCapture: isCapture,
              isCheck: next.isCheck,
              canRecapture: canRecapture,
            ),
      tactic: found?.tactic,
      targets: found?.targets ?? const [],
      threat: threat,
    );
  }

  final MistakeCause cause;

  /// Whether the answer only ends an exchange in which nothing is lost.
  final bool isExchange;

  final Blow? blow;

  /// The name of the answer, if it has one, and the pieces it is about.
  final Tactic? tactic;
  final List<Square> targets;

  final Threat? threat;
}

Blow? _blowOf(
  Board before,
  NormalMove move,
  Board board,
  NormalMove answer, {
  required bool isCapture,
  required bool isCheck,
  required bool canRecapture,
}) {
  final target = answer.to;
  if (isCapture && target == move.to) return canRecapture ? Blow.movedTraded : Blow.movedFree;
  if (slidersOf(board).has(answer.from) && between(answer.from, target).has(move.from)) {
    return Blow.openedLine;
  }
  if (isCapture) {
    final piece = board.pieceAt(target);
    // A pawn that is taken en passant is not on the square.
    if (piece == null) return null;
    if (canRecapture) return Blow.otherTraded;
    if (before.attacksTo(target, piece.color).isNotEmpty) return Blow.otherUnguarded;
    return before.attacksTo(target, piece.color.opposite).isNotEmpty ? Blow.otherLoose : null;
  }
  return isCheck ? Blow.check : null;
}

/// Whether the piece on [from] can go to [to] without being lost there.
bool _isSafeAt(Position position, Square from, Square to) {
  final board = position.board;
  final taken = board.roleAt(to);
  if (taken != null && valueOf(taken) >= valueOf(board.roleAt(from)!)) return true;
  return !canBeWon(position.playUnchecked(NormalMove(from: from, to: to)).board, to);
}

/// The most valuable piece that the quiet move [answer] attacks and could win.
Threat? _threatOf(
  Position before,
  NormalMove mistake,
  Position position,
  NormalMove answer,
  Position next,
) {
  final board = next.board;
  final side = next.turn;
  final targets = [
    for (final square in board.bySide(side).squares)
      if (!const {Role.pawn, Role.king}.contains(board.roleAt(square)) &&
          board.attacksTo(square, side.opposite).has(answer.to) &&
          canBeWon(board, square))
        square,
  ]..sort((a, b) => valueOf(board.roleAt(b)!).compareTo(valueOf(board.roleAt(a)!)));
  final target = targets.firstOrNull;
  if (target == null) return null;

  final attacker = board.roleAt(answer.to);
  // Castling, where the king is not on the square of the move.
  if (attacker == null) return null;
  final canTakeAttacker = legalMovesTo(next, answer.to).any(
    (from) => valueOf(board.roleAt(from)!) <= valueOf(attacker) || _isSafeAt(next, from, answer.to),
  );
  final flights = next.legalMoves[target] ?? SquareSet.empty;
  final isTrapped = !canTakeAttacker && !flights.squares.any((to) => _isSafeAt(next, target, to));

  // Without the piece that moved there, the square would be free.
  final to = mistake.to;
  final without = board.removePieceAt(to);
  final isBlocked =
      isTrapped &&
      to != target &&
      board.sideAt(to) == side &&
      attacks(board.pieceAt(target)!, target, without.occupied).has(to) &&
      !canBeWon(without.removePieceAt(target).setPieceAt(to, board.pieceAt(target)!), to);
  return (
    square: target,
    role: board.roleAt(target)!,
    isTrapped: isTrapped,
    isBlockedByMistake: isBlocked,
  );
}
