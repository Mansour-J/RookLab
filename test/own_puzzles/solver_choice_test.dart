import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/own_puzzles/solver_choice.dart';

import '../support/chess.dart';

const _moves = ['a2a3', 'b2b3', 'c2c3'];

/// Lines with these scores for White: `#2` is a mate in two, and `-#2` one for Black.
SolverChoice _choice(List<Object> scores, {Side side = Side.white}) => SolverChoice([
  for (final (index, score) in scores.indexed)
    EngineLine(
      score: switch (score) {
        final int points => PawnScore(points),
        final String mate when mate.startsWith('-') => MateScore(
          Side.black,
          int.parse(mate.substring(2)),
        ),
        _ => MateScore(Side.white, int.parse((score as String).substring(1))),
      },
      moves: [move(_moves[index])],
    ),
], side);

void main() {
  for (final (scores, isUnique) in <(List<Object>, bool)>[
    ([400], true),
    ([400, 300], true),
    ([400, 301], false),
    (['#2', 168], true),
    (['#2', 169], false),
    (['#2', '#3'], false),
    // All mates in one are right, so the first move that is none counts.
    (['#1', '#1', 500], false),
    (['#1', '#1', 300], true),
    (['#1', '#1', '#2'], false),
    (['#1', '#1', '#1'], false),
    (['#1', '#1'], true),
    (['#1', 50], true),
    (['#1', 500], false),
    // Later is better for the one who is mated.
    (['-#5', '-#2'], true),
    (['-#5', '-#5'], false),
  ]) {
    test('$scores ${isUnique ? 'has' : 'does not have'} one answer', () {
      expect(_choice(scores).isUnique, isUnique);
    });
  }

  test('sees the scores from the side of the solver', () {
    expect(_choice([-400, -300], side: Side.black).isUnique, isTrue);
    expect(_choice([-400, -300], side: Side.black).points, 400);
    expect(_choice(['-#2', 0], side: Side.black).mate, 2);
  });

  test('other moves that win are right too, but never the one that was played', () {
    expect(_choice([602, 401, 358]).alternatives(), [move('b2b3'), move('c2c3')]);
    expect(_choice([602, 401, 358]).alternatives(played: move('b2b3')), [move('c2c3')]);
    expect(_choice([289, 102, 101]).alternatives(), isEmpty);
    expect(_choice(['#1', '#1', 100]).alternatives(), [move('b2b3')]);
  });

  test('an only move leaves nothing else that is good', () {
    // As Lichess has it: 0.7 of the winning chances from -1 to 1.
    expect(_choice([800, 100]).isOnlyMove, isTrue);
    expect(_choice([500, 150]).isOnlyMove, isFalse);
    expect(_choice([602, 401]).isOnlyMove, isFalse);
    expect(_choice([400]).isOnlyMove, isTrue);
    expect(_choice(['#1', '#1', 0]).isOnlyMove, isFalse);
    expect(_choice(['#1', 50]).isOnlyMove, isTrue);
  });
}
