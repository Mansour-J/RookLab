import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/sheets/solution_text.dart';

import '../support/sheets.dart';

void main() {
  List<SolutionWord> read(String pgn) => solutionOf(entryOf(pgn).game.start);

  String textOf(String pgn) => read(pgn).map((word) => word.text).join(' ');

  test('The solution has the moves with pieces that everybody can read', () {
    expect(textOf(mateInOne), '4. ♛xf7#');
  });

  test('Variations are in brackets, right after the move that they could replace', () {
    expect(
      textOf(backRank),
      'Look at the back rank. 1… h6! (1… ♚f8? 2. ♜d8+ ♚e7 3. ♜a8 (3. ♜h8?? ♚d6)) 2. ♜d8+ '
      'and the king is safe 2… ♚h7',
    );
  });

  test('Only the main line stands out', () {
    expect(
      [
        for (final word in read(backRank))
          if (word.isMainLine) word.text,
      ],
      ['1… h6!', '2. ♜d8+', '2… ♚h7'],
    );
  });

  test('Without moves and words there is no solution', () {
    expect(read('[FEN "8/8/8/8/8/1k6/8/K7 w - - 0 1"]\n\n*'), isEmpty);
  });
}
