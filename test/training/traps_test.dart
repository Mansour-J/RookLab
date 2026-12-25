import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/training/traps.dart';

void main() {
  for (final trap in Trap.values) {
    test('${trap.title} can be played, and is written as it should be', () {
      final moves = trap.game.moves;
      expect(moves.map((move) => move.san).join(' '), trap.moves);
      // The other side goes wrong, and the user has the last word.
      expect(moves[trap.mistake - 1].side, trap.side.opposite);
      expect(moves.last.side, trap.side);
      expect(trap.moves.endsWith('#'), moves.last.position.isCheckmate);
    });
  }
}
