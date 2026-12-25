import 'package:dartchess/dartchess.dart';

// The rules in this folder that name what a move does are based on those of BlunderFind. They only know
// the rules of chess and what pieces are worth, and they are strict: no name is better than a wrong one.

/// The classic ways to attack two things at once.
enum Tactic {
  /// One piece attacks two.
  fork,

  /// A piece cannot leave, because a more valuable one is behind it.
  pin,

  /// A valuable piece has to leave, and gives up the one behind it.
  skewer,

  /// A piece leaves, and the one behind it attacks something.
  discoveredAttack,
}

/// What a piece is worth in pawns. Nothing is worth a king.
int valueOf(Role role) => switch (role) {
  Role.pawn => 1,
  Role.knight || Role.bishop => 3,
  Role.rook => 5,
  Role.queen => 9,
  Role.king => 100,
};

/// The pieces that can go in straight lines.
SquareSet slidersOf(Board board) => board.rooks | board.bishops | board.queens;

/// Whether the other side would win something by taking the piece on [square].
bool canBeWon(Board board, Square square) {
  final piece = board.pieceAt(square)!;
  final attackers = board.attacksTo(square, piece.color.opposite);
  if (attackers.isEmpty) return false;
  return board.attacksTo(square, piece.color).isEmpty ||
      attackers.squares.any((it) => valueOf(board.roleAt(it)!) < valueOf(piece.role));
}

/// The legal moves to [square], by where they start.
Iterable<Square> legalMovesTo(Position position, Square square) =>
    position.legalMoves.entries.where((entry) => entry.value.has(square)).map((entry) => entry.key);

/// The name of the tactic that [move] is, and the pieces it is about. Null if it has none.
///
/// It says nothing about whether the move is good: ask only about a move that is known to be.
({Tactic tactic, List<Square> targets})? tacticOf(Position position, Move move) {
  if (move is! NormalMove) return null;
  final NormalMove(:from, :to) = move;
  final me = position.turn;
  final before = position.board;
  // Castling moves the king onto the rook.
  if (before.sideAt(to) == me) return null;
  final after = position.playUnchecked(move);
  final lines = _Lines(before, after.board, from: from, to: to, me: me);
  return lines.discoveredAttack ??
      (_staysThere(after, to) ? lines.fork ?? lines.skewer ?? lines.pin : null);
}

/// Whether the side to move can neither take the piece on [square] nor exchange it.
bool _staysThere(Position position, Square square) {
  final board = position.board;
  final piece = board.pieceAt(square)!;
  final takers = legalMovesTo(position, square);
  return takers.isEmpty ||
      board.attacksTo(square, piece.color).isNotEmpty &&
          takers.every((taker) => valueOf(board.roleAt(taker)!) > valueOf(piece.role));
}

/// What the pieces of one side attack before and after a move.
class _Lines {
  _Lines(this.before, this.after, {required this.from, required this.to, required this.me});

  final Board before;
  final Board after;
  final Square from;
  final Square to;
  final Side me;

  late final _role = after.roleAt(to)!;

  /// Whether a piece with this [role] threatens to take what is on [square].
  bool _isWorthTaking(Square square, Role role) {
    final target = after.roleAt(square)!;
    if (target == Role.king) return true;
    if (target == Role.pawn) return false;
    return valueOf(target) > valueOf(role) || after.attacksTo(square, me.opposite).isEmpty;
  }

  bool _attacksNow(Square target) => after.attacksTo(target, me).has(to);
  bool _attackedBefore(Square target) => before.attacksTo(target, me).has(from);

  Iterable<Square> get _theirs => after.bySide(me.opposite).squares;

  ({Tactic tactic, List<Square> targets})? get fork {
    final targets = [
      for (final square in _theirs)
        if (_attacksNow(square) && _isWorthTaking(square, _role)) square,
    ];
    if (targets.length < 2 || targets.every(_attackedBefore)) return null;
    return (tactic: Tactic.fork, targets: targets);
  }

  /// The first two pieces in each direction from where the moved piece is now, if both are of the other
  /// side, and it did not aim at the same two before.
  late final List<(Square, Square)> _inLine = [
    if (slidersOf(after).has(to))
      for (final front in _theirs.where(_attacksNow))
        if (_behind(after, to, front) case final back?
            when after.sideAt(back) == me.opposite &&
                !(_attackedBefore(front) && _behind(before, from, front) == back))
          (front, back),
  ];

  /// The next piece after [front], as seen from [eye].
  static Square? _behind(Board board, Square eye, Square front) {
    final line = ray(eye, front);
    final others = [
      for (final square in (line & board.occupied).squares)
        // Seen from the eye, the front piece hides it.
        if (square != eye && square != front && between(eye, square).has(front)) square,
    ];
    return others.where((square) => (between(front, square) & board.occupied).isEmpty).firstOrNull;
  }

  ({Tactic tactic, List<Square> targets})? get skewer {
    for (final (front, back) in _inLine) {
      final value = valueOf(after.roleAt(front)!);
      if (value > valueOf(_role) &&
          valueOf(after.roleAt(back)!) < value &&
          _isWorthTaking(back, _role)) {
        return (tactic: Tactic.skewer, targets: [front, back]);
      }
    }
    return null;
  }

  ({Tactic tactic, List<Square> targets})? get pin {
    for (final (front, back) in _inLine) {
      final role = after.roleAt(front)!;
      final value = valueOf(after.roleAt(back)!);
      if (role != Role.pawn && value > valueOf(_role) && value > valueOf(role)) {
        return (tactic: Tactic.pin, targets: [front, back]);
      }
    }
    return null;
  }

  /// Counts only if the piece that left makes a threat too. Otherwise the other side has time to answer.
  ({Tactic tactic, List<Square> targets})? get discoveredAttack {
    for (final slider in (slidersOf(after) & after.bySide(me)).squares) {
      if (slider == to) continue;
      final role = after.roleAt(slider)!;
      for (final target in _theirs) {
        if (!after.attacksTo(target, me).has(slider) || !between(slider, target).has(from)) {
          continue;
        }
        final targetRole = after.roleAt(target)!;
        // What can take the attacker is not in danger.
        final takesFirst =
            valueOf(targetRole) <= valueOf(role) &&
            after.attacksTo(slider, me.opposite).has(target);
        if (takesFirst || !_isWorthTaking(target, role)) continue;
        final hasSecond = _theirs.any(
          (other) =>
              other != target &&
              _attacksNow(other) &&
              !_attackedBefore(other) &&
              _isWorthTaking(other, _role),
        );
        if (hasSecond) return (tactic: Tactic.discoveredAttack, targets: [target]);
      }
    }
    return null;
  }
}
