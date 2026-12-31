import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/insights/exchange.dart';
import 'package:rooklab/insights/tactics.dart';

/// What a quiet answer to a mistake wins one move later.
///
/// It is found by trying every reply. Where the rules of chess do not settle it, or the engine does not see an
/// advantage of that size, there is none: that is better than a wrong reason.
final class Danger {
  const Danger._({this.isMate = false, this.targets = const []});

  /// What [answer] threatens in [position], where the engine gives this [score]. Null if that is nothing that is
  /// sure, and for captures and checks: those say themselves what they do.
  static Danger? of(Position position, Move? answer, Score score) {
    if (answer is! NormalMove) return null;
    final next = position.playUnchecked(answer);
    final isCapture = next.board.occupied.size < position.board.occupied.size;
    if (next.isCheck || isCapture || !next.hasSomeLegalMoves) return null;
    if (next.withOtherTurn case final again? when _canMate(again)) {
      return const Danger._(isMate: true);
    }

    final me = position.turn;
    final board = next.board;
    final gains = {
      for (final square in board.bySide(me.opposite).diff(board.kings).squares)
        if (gainOn(board, square) case final gain when gain > 0) square: gain,
    };
    // What could be won before is not what the answer is about.
    final isNew = {for (final square in gains.keys) square: gainOn(position.board, square) == 0};
    if (!isNew.containsValue(true)) return null;

    final squares = gains.keys.toList()..sort((a, b) => gains[b]! - gains[a]!);
    var candidates = [
      for (final square in squares)
        if (isNew[square]!) [square],
      for (final (index, first) in squares.indexed)
        for (final second in squares.skip(index + 1))
          if (isNew[first]! || isNew[second]!) [first, second],
    ];
    int least(List<Square> targets) => targets.map((square) => gains[square]!).reduce(math.min);
    for (final move in _movesIn(next)) {
      final reply = _Reply(next, move, gains: gains, attacker: answer.to);
      candidates = [
        for (final candidate in candidates)
          // To save something at a price as high as that does not help.
          if (candidate.any(reply.loses) || reply.price >= least(candidate)) candidate,
      ];
      if (candidates.isEmpty) return null;
    }

    final targets = candidates.first;
    return _isWorth(least(targets), score, board, me) ? Danger._(targets: targets) : null;
  }

  /// Whether it threatens to mate with the next move.
  final bool isMate;

  /// Otherwise one or two pieces or pawns that can be taken now. No good reply saves it, or both of them.
  final List<Square> targets;

  /// Whether one of them is taken as soon as possible in what the engine expects, which is the [line] that begins with
  /// the answer. The rules see every reply, but not what happens elsewhere after taking.
  bool isTakenIn(List<Move> line) => switch (line) {
    [_, NormalMove(:final from, :final to), NormalMove(to: final taken), ...] => targets.any(
      (target) => taken == (target == from ? to : target),
    ),
    _ => false,
  };

  /// Whether the engine sees more for [side] than what is on the [board] already, about as much as this [gain]. It
  /// does not if whatever takes there is lost, or if the other side gets something for it.
  static bool _isWorth(int gain, Score score, Board board, Side side) {
    if (score is! PawnScore) return false;
    int worthOf(Side side) => [
      for (final square in board.bySide(side).diff(board.kings).squares)
        valueOf(board.roleAt(square)!),
    ].fold(0, (sum, value) => sum + value);
    final advantage = side == Side.white ? score.centipawns : -score.centipawns;
    return advantage - 100 * (worthOf(side) - worthOf(side.opposite)) >= 50 * gain;
  }
}

/// Every legal move, where a pawn on the last rank becomes a queen.
Iterable<NormalMove> _movesIn(Position position) sync* {
  for (final MapEntry(key: from, value: destinations) in position.legalMoves.entries) {
    for (final to in destinations.squares) {
      yield _moveIn(position, from, to);
    }
  }
}

NormalMove _moveIn(Position position, Square from, Square to) {
  final isPromotion = position.board.roleAt(from) == Role.pawn && SquareSet.backranks.has(to);
  return NormalMove(from: from, to: to, promotion: isPromotion ? Role.queen : null);
}

bool _canMate(Position position) =>
    _movesIn(position).any((move) => position.playUnchecked(move).isCheckmate);

/// One of the replies to a threat, and what it leaves to win.
class _Reply {
  _Reply(this._before, NormalMove move, {required this._gains, required this._attacker})
    : _from = move.from,
      _to = move.to,
      _took = _worthTaken(_before, move),
      _after = _before.playUnchecked(move);

  final Position _before;

  /// What could be won if this were not played, and on which squares.
  final Map<Square, int> _gains;

  final Square _from;
  final Square _to;

  /// Where the piece is that just moved.
  final Square _attacker;

  /// What it wins itself.
  final int _took;

  final Position _after;

  final Map<Square, bool> _isLost = {};

  /// Whether what was on [target] can still be won, and is worth at least what this took meanwhile.
  bool loses(Square target) => _isLost[target] ??= () {
    final square = target == _from ? _to : target;
    // Castling takes the rook elsewhere. It is not looked for there.
    if (_after.board.sideAt(square) != _before.turn) return false;
    final value = valueOf(_after.board.roleAt(square)!);
    // A piece that takes its like is exchanged, not lost. So is one that is given for the attacker.
    final isExchange = target == _from || _attacker == _to;
    if (value - _took < (isExchange ? _gains[target]! : 0)) return false;
    return gainOn(_after.board, square) > 0 &&
        legalMovesTo(_after, square).any((from) {
          final taken = _after.playUnchecked(_moveIn(_after, from, square));
          final counter = _bestGainIn(taken);
          // As much in return is no loss, unless it could be had without this reply too.
          final isAnswered = counter > value || counter == value && counter > _bestGainIn(_before);
          return !isAnswered && gainOn(taken.board, square) < value && !_canMate(taken);
        });
  }();

  /// What it loses besides what was in danger already, less what it takes.
  late final int price = () {
    if (_canMate(_after)) return valueOf(Role.king);
    final known = {for (final target in _gains.keys) target == _from ? _to : target};
    var price = 0;
    for (final move in _movesIn(_after)) {
      final won = _worthTaken(_after, move) - _took;
      if (won <= price || known.contains(move.to)) continue;
      final taken = _after.playUnchecked(move);
      final net = won - _bestGainIn(taken);
      if (net > price && !_canMate(taken)) price = net;
    }
    return price;
  }();

  /// What the side to move can win at most with one capture and what follows on that square.
  static int _bestGainIn(Position position) => [
    for (final square in position.board.bySide(position.turn.opposite).squares)
      if (position.board.roleAt(square) != Role.king) gainOn(position.board, square),
  ].fold(0, math.max);

  static int _worthTaken(Position position, NormalMove move) {
    final board = position.board;
    // Castling moves the king onto the rook.
    final isCapture = board.sideAt(move.to) == position.turn.opposite;
    final made = move.promotion == null ? 0 : valueOf(move.promotion!) - valueOf(Role.pawn);
    return (isCapture ? valueOf(board.roleAt(move.to)!) : 0) + made;
  }
}
