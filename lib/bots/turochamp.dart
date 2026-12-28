// Follows the Turochamp of Morlock, copyright (c) 2021 Henning Rohde, under the MIT licence:
// https://github.com/herohde/morlock/tree/main/cmd/turochamp
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/bots/look_ahead.dart';
import 'package:rooklab/bots/stage.dart';

/// The program that Alan Turing and David Champernowne wrote in 1948, when no computer could run it. Turing
/// played a game with it by working out every move on paper.
///
/// After looking ahead, it follows those moves that are "considerable", such as taking back. It judges first
/// by material, and only if that is equal by position.
final class Turochamp extends LookAhead {
  Turochamp(super.random);

  @override
  double judge(Stage stage, double low, double high) => _follow(stage, 0, low, high);

  double _follow(Stage stage, int depth, double low, double high) {
    if (stage.isDraw) return 0;
    if (stage.moves.isEmpty) return LookAhead.withoutMoves(stage, depth);
    // The last digit makes a difference only between positions that are equally good.
    var best = math.max(low, valueOf(stage) + random.nextInt(10));
    if (best >= high) return best;
    for (final candidate in choose(stage)) {
      final next = stage.play(candidate);
      if (!_isConsiderable(stage, candidate, next)) continue;
      best = math.max(best, -_follow(next, depth - 1, -high, -best));
      if (best >= high) break;
    }
    return best;
  }

  static bool _isConsiderable(Stage stage, Candidate candidate, Stage next) {
    if (candidate.taken case final taken? when !candidate.isEnPassant) {
      final takesBack = stage.last?.taken != null && stage.last!.to == candidate.to;
      if (takesBack || _halfPawns(candidate.role) < _halfPawns(taken)) return true;
      final Position(:board, :turn) = next.position;
      if (board.attacksTo(candidate.to, turn).isEmpty) return true;
    }
    return next.position.isCheckmate;
  }

  /// What the position is worth to the side to move, times ten.
  static double valueOf(Stage stage) {
    final Position(:board, :turn) = stage.position;
    final ratio = materialRatio(board, turn);
    final play = positionPlay(stage, turn) - positionPlay(stage, turn.opposite);
    return (ratio * 100).round() * 10000.0 + play * 10;
  }

  /// How many times as much the pieces of [side] are worth as the others. Negative if they are worth less,
  /// and 0 if both are worth the same.
  static double materialRatio(Board board, Side side) {
    final own = _materialOf(board, side);
    final other = _materialOf(board, side.opposite);
    if (own == other) return 0;
    return own > other ? own / other : -other / own;
  }

  static int _materialOf(Board board, Side side) {
    final own = board.bySide(side);
    var sum = 0;
    for (final role in Role.values) {
      if (role != Role.king) sum += _halfPawns(role) * (own & board.byRole(role)).size;
    }
    // A bare king counts as half a pawn, so that there is something to compare with.
    return math.max(1, sum);
  }

  static int _halfPawns(Role role) => switch (role) {
    Role.pawn => 2,
    Role.knight => 6,
    Role.bishop => 7,
    Role.rook => 10,
    Role.queen => 20,
    Role.king => 200,
  };

  /// How well the pieces of [side] stand, in tenths of a point: how far they can go, whether they are
  /// defended, how safe the king is, and what they threaten.
  static int positionPlay(Stage stage, Side side) {
    final board = stage.position.board;
    final own = board.bySide(side);
    final others = board.bySide(side.opposite);
    // As if it were the turn of this side.
    final position = stage.position.turn == side
        ? stage.position
        : stage.position.copyWith(turn: side, epSquare: null);
    var points = 0;

    if (position.castles.castlingRights.isIntersected(own)) points += 10;
    if (stage.hasCastled(side)) points += 10;
    final otherKing = board.kingOf(side.opposite);
    if (otherKing != null && board.attacksTo(otherKing, side).isNotEmpty) points += 5;

    var canMate = false;
    var canCastle = false;
    for (final MapEntry(key: from, value: targets) in position.legalMoves.entries) {
      if (targets.isEmpty) continue;
      final isPawn = board.pawns.has(from);
      final castling = targets & own;
      canCastle = canCastle || castling.isNotEmpty;
      if (!isPawn) {
        // To take something counts as two moves.
        points += _tenRoots[targets.size - castling.size + (targets & others).size];
      }
      canMate = canMate || _canMate(position, from, targets, isPawn: isPawn);
    }
    if (canMate) points += 10;
    if (canCastle) points += 10;

    for (final square in (own & (board.rooks | board.knights | board.bishops)).squares) {
      points += switch (board.attacksTo(square, side).size) {
        0 => 0,
        1 => 10,
        _ => 15,
      };
    }

    if (board.kingOf(side) case final king?) {
      // Where a queen could go from there, others could come from.
      points -= _tenRoots[(queenAttacks(king, board.occupied).diff(own)).size];
    }

    for (final square in (own & board.pawns).squares) {
      points += 2 * (side == Side.white ? square.rank - 1 : 6 - square.rank);
      if (board.attacksTo(square, side).diff(board.pawns).isNotEmpty) points += 3;
    }
    return points;
  }

  static bool _canMate(Position position, Square from, SquareSet targets, {required bool isPawn}) {
    for (final to in targets.squares) {
      final promotions = isPawn && SquareSet.backranks.has(to)
          ? const [Role.queen, Role.knight]
          : const [null];
      for (final promotion in promotions) {
        final next = position.playUnchecked(NormalMove(from: from, to: to, promotion: promotion));
        if (next.isCheckmate) return true;
      }
    }
    return false;
  }

  /// Ten times the square root of each number, rounded.
  static final _tenRoots = [for (var i = 0; i < 64; i++) (10 * math.sqrt(i)).round()];
}
