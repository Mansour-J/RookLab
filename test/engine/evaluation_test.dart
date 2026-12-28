import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/engine/evaluation.dart';

import '../support/chess.dart';

void main() {
  test('scores are the same if they say the same', () {
    // Not constants, which would be one object.
    final scores = [
      for (final number in [1, 1, 2]) ...[
        PawnScore(number),
        MateScore(Side.white, number),
        MateScore(Side.black, number),
      ],
    ];
    expect(scores.toSet(), hasLength(6));
  });

  test('scores say what they are when a test or a report shows them', () {
    expect('${const PawnScore(-35)}', contains('-35'));
    expect('${const MateScore(Side.black, 3)}', allOf(contains('black'), contains('3')));
  });

  test('tasks are the same if the engine would do the same', () {
    EngineTask task(List<String> moves, {int depth = 10, int lines = 1}) {
      final game = Game().playAll(moves);
      return EngineTask(
        start: game.start.position,
        moves: game.moves.map((node) => node.move),
        position: game.position,
        lines: lines,
        depth: depth,
      );
    }

    expect({
      task(['e2e4']),
      task(['e2e4']),
    }, hasLength(1));
    expect({
      task(['e2e4']),
      task(['d2d4']),
      task(['e2e4'], depth: 11),
      task(['e2e4'], lines: 2),
    }, hasLength(4));
  });
}
