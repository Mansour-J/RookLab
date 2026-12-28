import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/bots/attackers.dart';
import 'package:rooklab/bots/look_ahead.dart';

/// A position, as our characters see it.
final class Outlook {
  Outlook(this.position);

  final Position position;

  Board get board => position.board;

  late final _attackers = Attackers(board);

  /// How many times the pieces of [side] aim at the squares around the other king, and at the king itself.
  int pressureOf(Side side) {
    final king = board.kingOf(side.opposite)!;
    var count = 0;
    for (final square in kingAttacks(king).withSquare(king).squares) {
      count += _attackers.of(square, side).size;
    }
    return count;
  }

  /// The most that [side] can lose if the other side takes something, in pawns.
  int riskOf(Side side) {
    var worst = 0;
    for (final square in board.bySide(side).diff(board.kings).squares) {
      worst = math.max(worst, _attackers.lossOn(square));
    }
    return worst;
  }

  /// How many squares the pieces of [side] can go to without being taken by a pawn.
  int freedomOf(Side side) {
    final own = board.bySide(side);
    final others = board.bySide(side.opposite);
    final guarded = (others & board.pawns).squares.fold(
      SquareSet.empty,
      (all, square) => all | pawnAttacks(side.opposite, square),
    );
    var count = 0;
    for (final square in own.diff(board.pawns | board.kings).squares) {
      count += attacks(board.pieceAt(square)!, square, board.occupied).diff(own | guarded).size;
    }
    return count;
  }

  /// How far the pawns of [side] are over the middle of the board, or on the last rank before it.
  int spaceOf(Side side) {
    var ranks = 0;
    for (final square in board.piecesOf(side, Role.pawn).squares) {
      ranks += math.max(0, (side == Side.white ? square.rank : 7 - square.rank) - 2);
    }
    return ranks;
  }

  /// How many pieces of [side] nothing defends, other than the king.
  int looseOf(Side side) => board
      .bySide(side)
      .diff(board.kings)
      .squares
      .where((square) => _attackers.of(square, side).isEmpty)
      .length;

  /// Whether [side] could take back on [square].
  bool canTakeOn(Square square, Side side) => _attackers.of(square, side).isNotEmpty;

  /// How many pieces of [side] the other side has too, on the same place on its own half of the board.
  int symmetryOf(Side side) => board
      .bySide(side)
      .squares
      .where(
        (square) => board.piecesOf(side.opposite, board.roleAt(square)!).has(Square(square ^ 56)),
      )
      .length;

  /// The pieces that are left, other than kings and pawns.
  int get pieces => board.occupied.diff(board.kings | board.pawns).size;
}

/// A move that a character thinks about, and what it would do.
final class Idea {
  Idea(this.before, this.move, {this.last}) : after = Outlook(before.position.playUnchecked(move));

  final Outlook before;
  final NormalMove move;
  final Outlook after;

  /// What the other side has just played.
  final NormalMove? last;

  Side get side => before.position.turn;

  late final Role role = before.board.roleAt(move.from)!;

  bool get isCastling => before.board.bySide(side).has(move.to);

  /// The piece that is taken, if any.
  late final Role? taken = isCastling
      ? null
      : before.board.roleAt(move.to) ??
            (role == Role.pawn && move.to == before.position.epSquare ? Role.pawn : null);

  int get takenValue => taken == null ? 0 : LookAhead.valueOf(taken!);

  bool get givesCheck => after.position.isCheck;

  bool get isOpening => before.position.fullmoves <= 10;

  /// How many times more its pieces aim at the other king than before.
  late final int pressure = after.pressureOf(side) - before.pressureOf(side);

  /// Whether it takes a pawn from the side of the other king.
  late final bool opensKing =
      taken == Role.pawn && kingAttacks(before.board.kingOf(side.opposite)!).has(move.to);

  /// What it gives up, if the other side takes the best it can: more than what was taken, in pawns.
  late final int price = math.max(0, after.riskOf(side) - takenValue);

  /// What it wins, if the other side takes the best it can.
  late final int profit = math.max(0, takenValue - after.riskOf(side));

  /// What it threatens to take next, in pawns.
  late final int threat = after.riskOf(side.opposite);

  /// How many squares fewer the pieces of the other side can go to than before.
  late final int restraint = before.freedomOf(side.opposite) - after.freedomOf(side.opposite);

  /// How many squares more its own pieces can go to than before.
  late final int freedom = after.freedomOf(side) - before.freedomOf(side);

  /// How much further its pawns are than before.
  late final int space = after.spaceOf(side) - before.spaceOf(side);

  /// The value of the pieces that go off the board, if this takes something of the same value as what takes
  /// it, or takes back.
  late final int exchange = switch (taken) {
    null => 0,
    _ when last?.to == move.to && role != Role.pawn => takenValue,
    _ when takenValue == LookAhead.valueOf(role) && after.canTakeOn(move.to, side.opposite) =>
      takenValue,
    _ => 0,
  };

  /// The value of a piece that the other side could exchange now, but could not before.
  late final int offer = _offer();

  int _offer() {
    if (role == Role.pawn || role == Role.king || taken != null) return 0;
    final value = LookAhead.valueOf(role);
    final others = after.board.bySide(side.opposite);
    final meets = attacks(Piece(color: side, role: role), move.to, after.board.occupied) & others;
    final hasEqual = meets.squares.any(
      (square) => LookAhead.valueOf(after.board.roleAt(square)!) == value,
    );
    return hasEqual && after.canTakeOn(move.to, side) ? value : 0;
  }

  /// Whether a pawn walks up to a pawn of the other side, so that neither can move on.
  late final bool locks =
      role == Role.pawn &&
      taken == null &&
      switch (move.to + (side == Side.white ? 8 : -8)) {
        final ahead when ahead >= 0 && ahead < 64 =>
          after.board.piecesOf(side.opposite, Role.pawn).has(Square(ahead)),
        _ => false,
      };

  /// Whether a pawn leaves its place in front of its own king, after that has left the centre.
  late final bool exposesKing = switch (before.board.kingOf(side)) {
    final king? =>
      role == Role.pawn &&
          king.file != File.d &&
          king.file != File.e &&
          (king.file - move.from.file).abs() <= 1 &&
          (king.rank - move.from.rank).abs() <= 2,
    null => false,
  };

  /// How many of its pieces more stand opposite the same piece of the other side than before.
  late final int symmetry = after.symmetryOf(side) - before.symmetryOf(side);
}
