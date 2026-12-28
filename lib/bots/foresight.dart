import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/bots/idea.dart';
import 'package:rooklab/bots/look_ahead.dart';
import 'package:rooklab/bots/stage.dart';
import 'package:rooklab/maia/maia.dart';

/// Guesses what people with a certain rating would answer, and what that would lead to.
final class Foresight {
  Foresight(this._chances, this._positions, {required this.rating});

  final Chances _chances;

  /// How the game got to the position in which there is a move to be found, which is the last of these.
  final List<Position> _positions;

  final int rating;

  /// What mate is worth, in pawns.
  static const _mate = 20;

  /// How much more people give away with their likely answers to the [idea] than with the best of them, in
  /// pawns. That is much for a trap that few people see, and nothing for what is won anyway.
  double trapIn(Idea idea) {
    final position = idea.after.position;
    if (position.isGameOver) return 0;
    final answers = _chances([..._positions, position], rating: rating).entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final material = _materialOf(idea.before.board, idea.side);
    var seen = 0.0;
    var hope = 0.0;
    var sure = _mate;
    for (final MapEntry(key: answer, value: chance) in answers) {
      final next = position.playUnchecked(answer);
      final won = next.isCheckmate
          ? -_mate
          : _materialOf(next.board, idea.side) - material + _bestTakeIn(next);
      sure = math.min(sure, won);
      hope += chance * won.clamp(0, _mate);
      seen += chance;
      if (seen > 0.9) break;
    }
    return hope / seen - math.max(0, sure);
  }

  /// What the side to move wins with its best move, if the other side then takes the best it can.
  static int _bestTakeIn(Position position) {
    final before = Outlook(position);
    var best = -_mate;
    for (final Candidate(:move) in candidatesIn(position)) {
      final idea = Idea(before, move);
      if (idea.after.position.isCheckmate) return _mate;
      best = math.max(best, idea.profit - idea.price);
    }
    return best == -_mate ? 0 : best;
  }

  static int _materialOf(Board board, Side side) {
    var sum = 0;
    for (final (square, piece) in board.pieces) {
      if (board.kings.has(square)) continue;
      final value = LookAhead.valueOf(piece.role);
      sum += piece.color == side ? value : -value;
    }
    return sum;
  }
}
