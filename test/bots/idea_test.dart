import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/bots/idea.dart';

import '../support/chess.dart';

Idea _idea(String fen, String uci, {String? last}) => Idea(
  Outlook(positionFrom(fen)),
  move(uci) as NormalMove,
  last: last == null ? null : move(last) as NormalMove,
);

void main() {
  test('it knows what is taken, also in passing', () {
    final passing = _idea('4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 2', 'e5d6');
    expect((passing.taken, passing.takenValue), (Role.pawn, 1));
    final castling = _idea('4k3/8/8/8/8/8/8/4K2R w K - 0 1', 'e1h1');
    expect((castling.isCastling, castling.taken), (true, null));
  });

  test('a protected piece has its price, and winning one a profit', () {
    // The queen takes a pawn that another defends.
    final greedy = _idea('4k3/2p5/3p4/8/8/8/3Q4/4K3 w - - 0 1', 'd2d6');
    expect((greedy.price, greedy.profit), (8, 0));
    final wise = _idea('4k3/8/3n4/8/8/8/3Q4/4K3 w - - 0 1', 'd2d6');
    expect((wise.price, wise.profit), (0, 3));
  });

  test('it sees what it threatens to take next', () {
    expect(_idea('r3k3/8/8/3N4/8/8/8/4K3 w - - 0 1', 'd5c7').threat, 5);
  });

  test('it counts what aims at the other king', () {
    // On h7, h8, and the king itself.
    expect(_idea('6k1/5ppp/8/8/8/8/8/3QK3 w - - 0 1', 'd1h5').pressure, greaterThan(0));
    expect(_idea('6k1/5ppp/8/7Q/8/8/8/4K3 w - - 0 1', 'h5a5').pressure, lessThan(0));
  });

  test('it knows when it opens the position of the other king', () {
    const fen = '6k1/p4ppp/8/8/8/3B4/8/4K3 w - - 0 1';
    expect(_idea(fen, 'd3h7').opensKing, isTrue);
    expect(_idea(fen, 'd3c4').opensKing, isFalse);
    expect(_idea('6k1/p4ppp/8/8/3B4/8/8/4K3 w - - 0 1', 'd4a7').opensKing, isFalse);
  });

  test('it counts the squares that it takes away and wins', () {
    // From e4 the pawn attacks one of the eight squares that the knight on d6 can go to, and takes away e4.
    final idea = _idea('4k3/8/3n4/8/8/8/4P3/2B1K3 w - - 0 1', 'e2e4');
    expect(idea.restraint, 1);
    expect(idea.space, 1);
    // The bishop on c1 cannot go past e3.
    expect(_idea('4k3/8/8/8/8/8/4P3/2B1K3 w - - 0 1', 'e2e3').freedom, lessThan(0));
  });

  test('it knows an exchange from a gift', () {
    const fen = '3qk3/8/8/8/8/8/8/3QK3 w - - 0 1';
    expect(_idea(fen, 'd1d8').exchange, 9);
    // Nothing would take back.
    expect(_idea('3q2k1/8/8/8/8/8/8/3QK3 w - - 0 1', 'd1d8').exchange, 0);
    // Taking back is part of an exchange, whatever it is that takes.
    expect(_idea('3Rk3/8/8/8/8/8/8/4K3 b - - 0 1', 'e8d8', last: 'd1d8').exchange, 5);
  });

  test('it knows when it offers an exchange', () {
    const fen = '3qk3/8/8/8/8/8/8/Q2RK3 w - - 0 1';
    expect(_idea(fen, 'a1d4').offer, 9);
    // The other queen would simply win this one.
    expect(_idea('3qk3/8/8/8/8/8/8/Q3K3 w - - 0 1', 'a1d4').offer, 0);
  });

  test('it knows when a pawn meets another, or leaves the king', () {
    expect(_idea('4k3/8/4p3/8/4P3/8/8/4K3 w - - 0 1', 'e4e5').locks, isTrue);
    expect(_idea('4k3/4p3/8/8/4P3/8/8/4K3 w - - 0 1', 'e4e5').locks, isFalse);
    expect(_idea('4k3/8/8/8/8/8/P4PPP/6K1 w - - 0 1', 'g2g4').exposesKing, isTrue);
    expect(_idea('4k3/8/8/8/8/8/P4PPP/6K1 w - - 0 1', 'a2a4').exposesKing, isFalse);
    expect(_idea(kInitialFEN, 'f2f4').exposesKing, isFalse);
  });

  test('to copy a move is to stand opposite each other again', () {
    const fen = 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1';
    expect(Outlook(Chess.initial).symmetryOf(Side.white), 16);
    expect(_idea(fen, 'e7e5').symmetry, 1);
    expect(_idea(fen, 'd7d5').symmetry, lessThan(0));
  });
}
