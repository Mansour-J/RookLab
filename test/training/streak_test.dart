import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/runs.dart';
import 'package:rooklab/training/streak.dart';

import '../support/chess.dart';
import '../support/puzzles.dart';

final _solution = move('d1d8');

void main() {
  test('goes on until the first wrong move', () {
    var run = StreakRun(shortPuzzle('a')).reply().attempt(_solution);
    expect((run.score, run.highest, run.end), (1, 1000, null));
    run = run.next(shortPuzzle('b', rating: 1200)).reply().attempt(_solution);
    expect((run.score, run.highest), (2, 1200));
    run = run.next(shortPuzzle('c', rating: 1300)).reply().attempt(move('d1d7'));
    expect((run.score, run.highest, run.moves, run.end), (2, 1200, 3, RunEnd.mistake));
    expect(run.attempt(_solution), same(run));
    expect(run.skip(), same(run));
    expect(run.next(shortPuzzle('d')), same(run));
  });

  test('one move can be skipped, not the whole puzzle', () {
    var run = StreakRun(longPuzzle('a'));
    expect(run.canSkip, isFalse, reason: 'the other side has to begin');
    run = run.reply().skip();
    expect((run.hasSkipped, run.score, run.moves), (true, 0, 0));
    expect(run.exercise.isDone, isFalse);
    run = run.reply();
    expect(run.canSkip, isFalse);
    expect(run.skip(), same(run));
    expect(run.attempt(_solution).score, 1);
  });

  test('skipping the last move solves the puzzle', () {
    final run = StreakRun(shortPuzzle('a')).reply().skip();
    expect((run.score, run.end), (1, null));
    expect(run.next(shortPuzzle('b')).reply().canSkip, isFalse);
  });

  test('ends well when there are no more puzzles', () {
    final run = StreakRun(shortPuzzle('a')).reply().attempt(_solution).finish();
    expect((run.score, run.end), (1, RunEnd.outOfPuzzles));
  });

  test('goes on after the app was closed', () {
    final run = StreakRun(shortPuzzle('a'))
        .reply()
        .skip()
        .next(longPuzzle('b', rating: 1234))
        .reply()
        .attempt(move('h2h3'));
    final again = StreakRun.fromJson(run.toJson());
    expect((again.score, again.moves, again.highest), (1, 1, 1000));
    expect(again.hasSkipped, isTrue);
    expect(again.seen, {'a', 'b'});
    expect((again.puzzle.id, again.puzzle.rating), ('b', 1234));
    expect(again.puzzle.themes, [PuzzleTheme.mateIn2]);
    // From its beginning.
    expect(again.exercise.isAnswerDue, isTrue);
    expect(again.exercise.line, run.exercise.line);
    expect(again.toJson(), run.toJson());
    for (final text in ['', '7', '{}', '{"puzzle": 1}']) {
      expect(() => StreakRun.fromJson(text), throwsA(anything), reason: text);
    }
  });

  test('there are as many puzzles as on Lichess', () {
    expect(streakSteps.fold(0, (sum, step) => sum + step.count), 149);
  });
}
