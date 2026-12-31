import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/insights/danger.dart';
import 'package:rooklab/insights/mistake_cause.dart';
import 'package:rooklab/insights/tactics.dart';
import 'package:rooklab/library/game_report.dart';

/// How a side stands, for people who do not think in pawns.
enum Standing {
  losing,
  worse,
  slightlyWorse,
  equal,
  slightlyBetter,
  better,
  winning;

  /// How [side] stands with this [score]. The limits are 0.3, 1 and 3 pawns.
  factory Standing.of(Score score, Side side) {
    final chances = score.winningChances;
    return switch (side == Side.white ? chances : 1 - chances) {
      <= 0.249 => losing,
      <= 0.409 => worse,
      <= 0.472 => slightlyWorse,
      < 0.528 => equal,
      < 0.591 => slightlyBetter,
      < 0.751 => better,
      _ => winning,
    };
  }
}

typedef PieceOnSquare = ({Role role, Square square});

/// What a move does, as far as the rules of chess can tell. A quiet move that does nothing in particular
/// has nothing here: that is better than a made-up reason.
final class MoveIdeas {
  const MoveIdeas._({
    this.captured,
    this.isCheck = false,
    this.isMate = false,
    this.tactic,
    this.tacticPieces = const [],
    this.threatens = const [],
    this.rescues,
    this.saves = const [],
    this.protects = const [],
  });

  factory MoveIdeas.of(Position position, Move move) {
    if (move is! NormalMove) return const MoveIdeas._();
    final NormalMove(:from, :to) = move;
    final me = position.turn;
    final before = position.board;
    final next = position.playUnchecked(move);
    final after = next.board;
    if (before.sideAt(to) == me) {
      return MoveIdeas._(isCheck: next.isCheck, isMate: next.isCheckmate);
    }

    final role = before.roleAt(from)!;
    final isCapture = after.occupied.size < before.occupied.size;
    final captured = isCapture ? (role: before.roleAt(to) ?? Role.pawn, square: to) : null;
    final found = tacticOf(position, move);
    final targets = found?.targets ?? const <Square>[];

    // What a piece that is lost anyway attacks is not in danger.
    final isGivenAway =
        canBeWon(after, to) && !(captured != null && valueOf(captured.role) >= valueOf(role));
    bool isRealThreat(Square target) => after
        .attacksTo(target, me)
        .squares
        .any((attacker) => attacker == to ? !isGivenAway : !canBeWon(after, attacker));

    final others = [
      for (final piece in _pieces(after, me))
        if (piece.square != to) piece,
    ];
    final saved = [
      for (final piece in others)
        if (canBeWon(before, piece.square) && !canBeWon(after, piece.square)) piece,
    ];
    return MoveIdeas._(
      captured: captured,
      isCheck: next.isCheck,
      isMate: next.isCheckmate,
      tactic: found?.tactic,
      tacticPieces: [for (final square in targets) (role: after.roleAt(square)!, square: square)],
      threatens: [
        for (final piece in _pieces(after, me.opposite))
          if (!targets.contains(piece.square) &&
              !canBeWon(before, piece.square) &&
              canBeWon(after, piece.square) &&
              isRealThreat(piece.square))
            piece,
      ].take(_most).toList(),
      rescues:
          role != Role.pawn &&
              role != Role.king &&
              !isCapture &&
              canBeWon(before, from) &&
              !canBeWon(after, to)
          ? (role: role, square: from)
          : null,
      saves: saved.take(_most).toList(),
      protects: [
        for (final piece in others)
          if (!saved.contains(piece) &&
              // Everybody develops their pieces, so that says nothing about the move.
              !SquareSet.backrankOf(me).has(piece.square) &&
              before.attacksTo(piece.square, me).isEmpty &&
              before.attacksTo(piece.square, me.opposite).isEmpty &&
              after.attacksTo(piece.square, me).isNotEmpty)
            piece,
      ].take(_most).toList(),
    );
  }

  /// More than this of a kind is a list, not an explanation.
  static const _most = 2;

  final PieceOnSquare? captured;
  final bool isCheck;
  final bool isMate;

  final Tactic? tactic;
  final List<PieceOnSquare> tacticPieces;

  /// The pieces that can now be won and could not before, besides those of the [tactic].
  final List<PieceOnSquare> threatens;

  /// The piece that moved, where it was, if it was in danger there and is not any more.
  final PieceOnSquare? rescues;

  /// Other pieces that were in danger and are not any more.
  final List<PieceOnSquare> saves;

  /// Other pieces that have left the back rank, and that nothing protected before.
  final List<PieceOnSquare> protects;

  /// The pieces of [side] that are not pawns or the king, the most valuable first.
  static List<PieceOnSquare> _pieces(Board board, Side side) => [
    for (final role in const [Role.queen, Role.rook, Role.bishop, Role.knight])
      for (final square in board.piecesOf(side, role).squares) (role: role, square: square),
  ];
}

/// Everything that can be said about a move that was not good. It all follows from what the engine found
/// and from the rules of chess, so the same position always gets the same answers.
final class Explanation {
  Explanation(this.move)
    : before = Standing.of(move.before.score, move.node.side),
      after = Standing.of(move.after.score, move.node.side),
      missedMate = _mateFor(move.node.side, move.before.score),
      mateAgainst = _mateFor(move.node.side.opposite, move.after.score),
      best = _named(move.positionBefore, move.before.line.firstOrNull),
      answer = _named(move.node.position, move.after.line.firstOrNull),
      punishment = Punishment.of(move);

  final ReviewedMove move;

  final Standing before;
  final Standing after;

  /// In how many moves there was a mate for the side that moved.
  final int? missedMate;

  /// In how many moves there is a mate against it.
  final int? mateAgainst;

  /// What the engine would have played.
  final MoveNode? best;

  /// The best answer of the other side.
  final MoveNode? answer;

  final Punishment punishment;

  late final MoveIdeas? bestIdeas = best == null
      ? null
      : MoveIdeas.of(move.positionBefore, best!.move);

  late final MoveIdeas? answerIdeas = answer == null
      ? null
      : MoveIdeas.of(move.node.position, answer!.move);

  /// What the best answer wins one move later, if it takes nothing now.
  late final Danger? danger = switch (Danger.of(
    move.node.position,
    move.after.line.firstOrNull,
    move.after.score,
  )) {
    final danger? when danger.isMate || danger.isTakenIn(move.after.line) => danger,
    _ => null,
  };

  static int? _mateFor(Side side, Score score) => switch (score) {
    MateScore(:final winner, :final moves) when winner == side => moves,
    _ => null,
  };

  static MoveNode? _named(Position position, Move? move) =>
      move == null ? null : Game(position).play(move).moves.single;
}
