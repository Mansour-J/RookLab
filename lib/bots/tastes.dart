import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/bots/idea.dart';

/// How much a character likes an idea. With each point it plays such a move almost three times as often.
///
/// These numbers were found by trying them on games, with an eye on what they cost in strength.
double tasteOf(Character character, Idea idea) => switch (character) {
  Character.comet => _comet(idea),
  Character.magnet => _magnet(idea),
  Character.spark => _spark(idea),
  Character.granite => _granite(idea),
  Character.clamp => _clamp(idea),
  Character.frost => _frost(idea),
  Character.echo => _echo(idea),
  // It likes what the other side makes of a move, and not the move itself.
  Character.mirage => 0,
};

double _comet(Idea idea) {
  if (idea.exchange == 9 || idea.offer == 9) return -2.5;
  if (idea.role != Role.queen) return 0;
  final isAtHome = idea.move.from == (idea.side == Side.white ? Square.d1 : Square.d8);
  return idea.isOpening ? (isAtHome ? 3.5 : 1.5) : 0.7;
}

double _magnet(Idea idea) => idea.taken != null
    ? 5 + 0.2 * idea.takenValue - 0.6 * idea.price
    : 0.3 * math.min(idea.threat, 5) - 0.3 * idea.price;

double _spark(Idea idea) =>
    (idea.givesCheck ? 1.2 : 0) +
    0.4 * idea.pressure +
    (idea.opensKing ? 1 : 0) +
    (idea.givesCheck || idea.pressure > 0 ? 0.5 * math.min(idea.price, 3) : 0) +
    (idea.exchange == 9 || idea.offer == 9 ? -1.5 : 0);

double _granite(Idea idea) =>
    (idea.isCastling ? 2.5 : 0) -
    0.5 * idea.price +
    (idea.exposesKing ? -1.2 : 0) +
    (idea.locks ? 0.8 : 0) -
    0.5 * (idea.after.looseOf(idea.side) - idea.before.looseOf(idea.side)) -
    (idea.role == Role.pawn && idea.taken != null ? 0.7 : 0);

double _clamp(Idea idea) {
  final cost = 0.5 * idea.price;
  if (idea.taken != null) {
    final opensFile = idea.role == Role.pawn && idea.taken == Role.pawn;
    return (idea.exchange > 0 ? -1 : 0) - (opensFile ? 1 : 0) - cost;
  }
  return 0.8 * idea.restraint + 0.1 * idea.freedom + idea.space + (idea.locks ? 2 : 0) - cost;
}

double _frost(Idea idea) {
  final cost = 0.5 * idea.price;
  if (idea.exchange > 0) return 2.5 + 0.35 * idea.exchange - cost;
  if (idea.offer > 0) return 2 + 0.35 * idea.offer - cost;
  if (idea.before.pieces <= 4 && (idea.role == Role.king || idea.role == Role.pawn)) {
    return 0.5 - cost;
  }
  return (idea.givesCheck && idea.taken == null ? -0.5 : 0) - cost;
}

/// It copies for as long as there is much to copy.
double _echo(Idea idea) {
  final isMirrored = idea.before.symmetryOf(idea.side) >= 10;
  return (isMirrored ? 2.5 : 0.8) * idea.symmetry;
}
