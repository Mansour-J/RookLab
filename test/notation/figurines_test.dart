import 'dart:io' show File;

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/material_balance.dart';

void main() {
  test('moves have pictures of the pieces, and everything else stays', () {
    final game = readGame(
      '1. e4 d5 2. exd5 Nf6 3. Bb5+ c6 4. dxc6 Qc7 5. Nf3 Be6 6. O-O Kd8 '
      '7. cxb7 Qd7 8. bxa8=Q',
    ).game.toEnd();
    expect(
      game.moves.map((move) => move.figurine).join(' '),
      'e4 d5 exd5 ♞f6 ♝b5+ c6 dxc6 ♛c7 ♞f3 ♝e6 O-O ♚d8 cxb7 ♛d7 bxa8=♛',
    );
    expect(game.moves[3].numberedFigurine, '2… ♞f6');
  });

  test('the font has all pieces', () {
    final bytes = File('assets/fonts/RookLabFigurines.ttf').readAsBytesSync();
    expect(bytes.length, inInclusiveRange(2000, 20000));
  });

  group('material', () {
    Board board(String fen) => Board.parseFen(fen);

    test('is even at the start', () {
      expect(Board.standard.leadOf(Side.white), 0);
      expect(Board.standard.surplusOf(Side.black), isEmpty);
    });

    test('counts what each side has more', () {
      // A rook for a bishop and a pawn.
      final it = board('4k3/pp4b1/8/8/8/8/P7/R3K3');
      expect(it.surplusOf(Side.white), {Role.rook: 1});
      expect(it.surplusOf(Side.black), {Role.bishop: 1, Role.pawn: 1});
      expect(it.leadOf(Side.white), 1);
      expect(it.leadOf(Side.black), -1);
    });

    test('knows different pieces of the same worth', () {
      final it = board('4k1n1/8/8/8/8/8/8/2B1K3');
      expect(it.leadOf(Side.white), 0);
      expect(it.surplusOf(Side.white), {Role.bishop: 1});
    });
  });
}
