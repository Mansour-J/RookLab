import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/traps.dart';

void main() {
  test('belong to the openings that the book says', () {
    final book = OpeningBook.parse(
      book: File('assets/training/book.txt').readAsStringSync(),
      names: File('assets/training/openings.tsv').readAsStringSync(),
    );
    for (final trap in Trap.values) {
      final names = {
        for (final node in trap.game.moves)
          // The book has American names, with straight apostrophes.
          ?book[node.position]?.name?.replaceAll('Defense', 'Defence').replaceAll("'", '’'),
      };
      if (trap.opening case final opening?) {
        expect(names, contains(contains(opening)), reason: trap.title);
      }
    }
  });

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
