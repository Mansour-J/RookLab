// Follows the Bernstein of Morlock, copyright (c) 2021 Henning Rohde, under the MIT licence:
// https://github.com/herohde/morlock/tree/main/cmd/bernstein
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/bots/look_ahead.dart';
import 'package:rooklab/bots/stage.dart';

/// The first program that played whole games of chess, by Alex Bernstein, Michael de V. Roberts, Timothy
/// Arbuckle and Martin Belsky, on an IBM 704 in 1957.
///
/// That computer needed eight minutes for a move, so it asked itself a list of questions to find the seven
/// most plausible moves, and looked at no others. It leaves nothing to chance: the same moves always get
/// the same answers.
final class Bernstein extends LookAhead {
  Bernstein(super.random);

  static const _width = 7;

  @override
  Move pick(Stage stage, {required int depth}) =>
      stage.position == Chess.initial ? _opening : super.pick(stage, depth: depth);

  static const _opening = NormalMove(from: Square.e2, to: Square.e4);

  @override
  List<Candidate> choose(Stage stage) => plausibleMoves(stage).take(_width).toList();

  /// The ratio of what both sides have, which makes it exchange when it is ahead.
  @override
  double judge(Stage stage, double low, double high) {
    final Position(:turn) = stage.position;
    final own = _pointsOf(stage.position, turn);
    final other = _pointsOf(stage.position, turn.opposite);
    if (own == other) return 0;
    return own > other ? own / other : -other / own;
  }

  static int _pointsOf(Position position, Side side) => math.max(
    1,
    mobility(position, side) +
        control(position.board, side, SquareSet.full) +
        kingDefence(position.board, side) +
        20 * material(position.board, side),
  );

  /// How many legal moves [side] has, or would have if it were its turn.
  static int mobility(Position position, Side side) {
    final own = position.turn == side ? position : position.copyWith(turn: side, epSquare: null);
    final pawns = position.board.pawns;
    var count = 0;
    for (final MapEntry(key: from, value: targets) in own.legalMoves.entries) {
      count += targets.size;
      // There are four pieces that it can become.
      if (pawns.has(from)) count += 3 * (targets & SquareSet.backranks).size;
    }
    return count;
  }

  /// How many of the [squares] have more pieces of [side] aiming at them than others.
  static int control(Board board, Side side, SquareSet squares) {
    var count = 0;
    for (var left = squares; left.isNotEmpty; left = left.withoutFirst()) {
      final square = left.first!;
      final own = board.attacksTo(square, side).size;
      if (own > 0 && own > board.attacksTo(square, side.opposite).size) count++;
    }
    return count;
  }

  /// How many of the squares around its king [side] controls.
  static int kingDefence(Board board, Side side) => switch (board.kingOf(side)) {
    final king? => control(board, side, kingAttacks(king)),
    null => 0,
  };

  static int material(Board board, Side side) {
    final own = board.bySide(side);
    return (own & board.pawns).size +
        3 * (own & (board.knights | board.bishops)).size +
        5 * (own & board.rooks).size +
        9 * (own & board.queens).size;
  }

  /// The legal moves that are worth a thought, the most plausible first.
  ///
  /// Out of check, it first tries to take, and then to block. Otherwise it asks whether it can win something,
  /// save a piece, or exchange one, and whether it can castle. If it can, it thinks of nothing else. If not,
  /// it asks whether it can develop a knight or a bishop, use the squares that a chain of pawns defends, move
  /// to an open file, or move a pawn, and only then comes everything else. Moves that lose a piece come last.
  static List<Candidate> plausibleMoves(Stage stage) {
    final position = stage.position;
    final moves = [
      for (final move in stage.moves)
        if (move.promotion == null || move.promotion == Role.queen) move,
    ];
    if (position.isCheck) return _sorted(moves, position.turn, _wayOutOfCheck);

    final ranks = {
      for (final move in moves)
        if (_rankOfExchange(position, move) case final rank?) move: rank,
    };
    if (moves.any((move) => move.isCastling)) {
      return _sorted([...ranks.keys], position.turn, (move) => ranks[move]!);
    }
    final quiet = _QuietMoves(position);
    for (final move in moves) {
      ranks[move] ??= isSafe(stage.play(move).position.board, move.role, move.to)
          ? quiet.rankOf(move)
          : 0;
    }
    return _sorted(moves, position.turn, (move) => ranks[move]!);
  }

  static int _wayOutOfCheck(Candidate move) => switch (move) {
    Candidate(taken: != null) => 2,
    Candidate(role: Role.king) => 0,
    _ => 1,
  };

  /// Null if the move neither wins, saves nor exchanges anything, and does not castle.
  static int? _rankOfExchange(Position position, Candidate move) {
    late final after = position.playUnchecked(move.move).board;
    late final isSafeThere = isSafe(after, move.role, move.to);
    final wins = switch (move) {
      Candidate(promotion: != null) => true,
      Candidate(isEnPassant: true) =>
        position.board.attacksTo(move.to, position.turn.opposite).isEmpty,
      Candidate(:final taken?) => _value(taken) > _value(move.role) || isSafeThere,
      _ => false,
    };
    if (wins) return 23;
    if (!isSafe(position.board, move.role, move.move.from) && isSafeThere) return 22;
    if (move.taken case final taken? when !move.isEnPassant && _value(taken) == _value(move.role)) {
      return 21;
    }
    return move.isCastling ? 20 : null;
  }

  /// Whether a piece with this [role] on [square] would not be lost: nothing attacks it, or it is defended and
  /// worth no more than what attacks it.
  static bool isSafe(Board board, Role role, Square square) {
    final side = board.sideAt(square)!;
    final attackers = board.attacksTo(square, side.opposite);
    if (attackers.isEmpty) return true;
    if (board.attacksTo(square, side).isEmpty) return false;
    return attackers.squares.every((it) => _value(board.roleAt(it)!) >= _value(role));
  }

  static int _value(Role role) => LookAhead.valueOf(role);

  /// By [rankOf], and among equals first pawns, those in the centre before the others, and then as far
  /// forward as possible.
  static List<Candidate> _sorted(
    List<Candidate> moves,
    Side side,
    int Function(Candidate move) rankOf,
  ) {
    final keys = {
      for (final move in moves)
        move:
            ((rankOf(move) * 10 + _rankOfPawn(move)) * 100 + _rankOfTarget(move.to, side)) * 1000 -
            _placeInList(move),
    };
    return moves..sort((a, b) => keys[b]!.compareTo(keys[a]!));
  }

  static int _rankOfPawn(Candidate move) =>
      move.role == Role.pawn ? const [1, 3, 6, 7, 8, 5, 4, 2][move.move.from.file] : 0;

  static int _rankOfTarget(Square to, Side side) =>
      side == Side.white ? to.rank * 8 + (7 - to.file) : (8 - to.rank) * 8 + (8 - (7 - to.file));

  /// The order in which the moves were found, which decides if everything else is equal.
  static int _placeInList(Candidate move) =>
      const [
            Role.queen,
            Role.rook,
            Role.knight,
            Role.bishop,
            Role.pawn,
            Role.king,
          ].indexOf(move.role) *
          64 +
      (move.move.from ^ 7);
}

/// What to do when there is nothing to win or lose.
final class _QuietMoves {
  _QuietMoves(Position position)
    : _side = position.turn,
      _pawns = position.board.pawns,
      _chain = _squaresOfChains(position.board, position.turn);

  final Side _side;
  final SquareSet _pawns;

  /// The squares that pawns defend which defend each other.
  final SquareSet _chain;

  static SquareSet _squaresOfChains(Board board, Side side) {
    final own = board.pawns & board.bySide(side);
    final defended = _attackedBy(own, side) & own;
    final defending = _attackedBy(defended, side.opposite) & own;
    return _attackedBy(defended | defending, side);
  }

  static SquareSet _attackedBy(SquareSet pawns, Side side) =>
      pawns.squares.fold(SquareSet.empty, (all, square) => all | pawnAttacks(side, square));

  int rankOf(Candidate move) {
    final NormalMove(:from) = move.move;
    final backRank = SquareSet.backrankOf(_side);
    return switch (move.role) {
      Role.knight || Role.bishop when backRank.has(from) => 13,
      != Role.king when _chain.has(move.to) => 12,
      Role.rook || Role.queen when !_isOpen(from.file) && _isOpen(move.to.file) => 11,
      Role.pawn => 10,
      _ => 1,
    };
  }

  bool _isOpen(File file) => (SquareSet.fromFile(file) & _pawns).isEmpty;
}
