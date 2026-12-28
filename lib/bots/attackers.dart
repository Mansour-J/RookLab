// Follows the exchanges of Sargon in Morlock, copyright (c) 2021 Henning Rohde, under the MIT licence:
// https://github.com/herohde/morlock/blob/main/cmd/sargon/sargon/exchange.go
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/bots/look_ahead.dart';

/// Which pieces aim at which squares, also from behind each other. A piece that is pinned to its king or
/// queen aims at nothing but what pins it.
final class Attackers {
  Attackers(this._board) {
    for (var index = 0; index < 64; index++) {
      _straight[index] = rookAttacks(Square(index), _board.occupied).value;
      _diagonal[index] = bishopAttacks(Square(index), _board.occupied).value;
    }
    _findPins();
  }

  final Board _board;

  /// What can be seen from each square along ranks and files, and along diagonals.
  final _straight = Int64List(64);
  final _diagonal = Int64List(64);

  /// The pieces that are pinned, and what pins them.
  final _pins = <Square, List<Square>>{};
  SquareSet _pinned = SquareSet.empty;

  void _findPins() {
    for (final side in Side.values) {
      final own = _board.bySide(side);
      final others = _board.bySide(side.opposite);
      for (final target in (own & (_board.kings | _board.queens)).squares) {
        for (final (seen, look, sliders) in [
          (SquareSet(_straight[target]), rookAttacks, others & _board.rooksAndQueens),
          (SquareSet(_diagonal[target]), bishopAttacks, others & _board.bishopsAndQueens),
        ]) {
          if (sliders.isEmpty) continue;
          for (final pinned in (seen & own).squares) {
            final behind = look(target, _board.occupied.withoutSquare(pinned)).diff(seen);
            final pinning = (behind & sliders).first;
            // A queen does not pin anything to another queen.
            if (pinning == null || _board.roleAt(pinning) == _board.roleAt(target)) continue;
            (_pins[pinned] ??= []).add(pinning);
            _pinned = _pinned.withSquare(pinned);
          }
        }
      }
    }
  }

  /// The pieces of [side] that may go to [target] as far as pins are concerned.
  SquareSet _freeFor(Square target, Side side) {
    final own = _board.bySide(side);
    if (_pinned.isDisjoint(own)) return own;
    var free = own.diff(_pinned);
    for (final MapEntry(key: pinned, value: pinning) in _pins.entries) {
      if (own.has(pinned) && pinning.length == 1 && pinning.single == target) {
        free = free.withSquare(pinned);
      }
    }
    return free;
  }

  /// The pieces of [side] that aim directly at [target].
  SquareSet _inFront(Square target, SquareSet free, Side side) =>
      free &
      (SquareSet(_straight[target]) & _board.rooksAndQueens |
          SquareSet(_diagonal[target]) & _board.bishopsAndQueens |
          knightAttacks(target) & _board.knights |
          kingAttacks(target) & _board.kings |
          pawnAttacks(side.opposite, target) & _board.pawns);

  /// What else of [free] aims at [target] when only [occupied] is still in the way.
  SquareSet _behind(Square target, SquareSet free, SquareSet occupied) =>
      free &
      occupied &
      (rookAttacks(target, occupied) & _board.rooksAndQueens |
          bishopAttacks(target, occupied) & _board.bishopsAndQueens);

  /// All pieces of [side] that aim at [target].
  SquareSet of(Square target, Side side) {
    final free = _freeFor(target, side);
    var all = _inFront(target, free, side);
    var occupied = _board.occupied;
    // Nothing gets past a king or a knight.
    var front = all.diff(_board.kings | _board.knights);
    while (front.isNotEmpty) {
      occupied = occupied.diff(front);
      front = _behind(target, free, occupied).diff(all);
      all = all | front;
    }
    return all;
  }

  /// How many pieces of [side] aim at each square, all squares together.
  int countOf(Side side) {
    var count = 0;
    for (var index = 0; index < 64; index++) {
      count += of(Square(index), side).size;
    }
    return count;
  }

  static const _byValue = [Role.pawn, Role.knight, Role.bishop, Role.rook, Role.queen, Role.king];

  /// What the pieces of [side] are worth that can take on [target], in the order in which they would: the
  /// cheapest first, but none before what stands in front of it.
  List<int> _valuesOf(Square target, Side side) {
    final free = _freeFor(target, side);
    var ready = _inFront(target, free, side);
    var occupied = _board.occupied;
    final values = <int>[];
    while (ready.isNotEmpty) {
      final role = _byValue.firstWhere((role) => ready.isIntersected(_board.byRole(role)));
      final next = (ready & _board.byRole(role)).first!;
      values.add(LookAhead.valueOf(role));
      ready = ready.withoutSquare(next);
      if (role != Role.king && role != Role.knight) {
        occupied = occupied.withoutSquare(next);
        ready = ready | _behind(target, free, occupied);
      }
    }
    return values;
  }

  /// What the owner of the piece on [target] loses there, if both sides take only for as long as it pays.
  int lossOn(Square target) {
    final Piece(:color, :role) = _board.pieceAt(target)!;
    return _gain(
      _valuesOf(target, color.opposite),
      _valuesOf(target, color),
      LookAhead.valueOf(role),
    );
  }

  /// What the side with the [takers] wins by taking something of this [value], or 0 if it had better not.
  static int _gain(List<int> takers, List<int> others, int value) =>
      takers.isEmpty ? 0 : math.max(0, value - _gain(others, takers.sublist(1), takers.first));

  /// What Sargon thinks that the owner of the piece on [target] wins there. It is negative if they lose
  /// something. This is a rule of thumb, and does not always say the same as [lossOn].
  int exchangeOn(Square target) {
    final Piece(:color, :role) = _board.pieceAt(target)!;
    var takers = _valuesOf(target, color.opposite);
    if (takers.isEmpty) return 0;
    var others = _valuesOf(target, color);
    var value = LookAhead.valueOf(role);
    var won = 0;
    var sign = -1;
    while (takers.isNotEmpty) {
      final taker = takers.removeAt(0);
      final pays =
          others.isEmpty ||
          taker <= value ||
          takers.isNotEmpty && taker + takers.first <= value + others.first;
      if (!pays) break;
      won += sign * value;
      sign = -sign;
      value = taker;
      (takers, others) = (others, takers);
    }
    return won;
  }
}
