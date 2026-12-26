import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/runs.dart';
import 'package:rooklab/training/storm.dart';

import '../support/chess.dart';
import '../support/puzzles.dart';

final _start = DateTime(2026);

DateTime _at(num seconds) => _start.add(Duration(milliseconds: (seconds * 1000).round()));

final _solution = move('d1d8');
final _wrong = move('d1d7');

/// The run after solving [count] short puzzles, the first at the start and one every second.
StormRun _solve(int count) {
  var run = StormRun(shortPuzzle('0')).reply();
  for (var i = 0; i < count; i++) {
    run = run.attempt(_solution, _at(i)).next(shortPuzzle('${i + 1}'), _at(i)).reply();
  }
  return run;
}

void main() {
  test('the clock starts with the first move', () {
    final run = StormRun(shortPuzzle('a'));
    expect(run.timeLeft(_at(999)), const Duration(minutes: 3));
    expect(run.tick(_at(999)).end, isNull);
    expect(run.attempt(_solution, _at(0)), same(run), reason: 'the other side has to begin');
    final begun = run.reply().attempt(_solution, _at(10));
    expect(begun.isRunning, isTrue);
    expect(begun.timeLeft(_at(30)), const Duration(seconds: 160));
  });

  test('the bonuses are those of Lichess', () {
    final bonuses = {
      for (var i = 0; i <= 60; i++)
        if (StormCombo.bonusAt(i) case final bonus?) i: bonus.inSeconds,
    };
    expect(bonuses, {5: 3, 12: 5, 20: 7, 30: 10, 40: 10, 50: 10, 60: 10});
  });

  test('the bar fills up to every bonus', () {
    expect([0, 1, 4, 5, 12, 16, 20, 25, 30, 33, 40, 45].map(StormCombo.progressOf), [
      0,
      0.2,
      0.8,
      0,
      0,
      0.5,
      0,
      0.5,
      0,
      0.3,
      0,
      0.5,
    ]);
    expect([0, 4, 5, 12, 20, 30, 44].map(StormCombo.nextBonus), [3, 3, 5, 7, 10, 10, 10]);
  });

  test('right moves in a row bring time', () {
    final run = _solve(5);
    expect(run.combo, 5);
    expect(run.clockChange, const Duration(seconds: 3));
    expect(run.timeLeft(_at(4)), const Duration(seconds: 180 - 4 + 3));
    expect(run.score, 5);
  });

  test('every move counts for the combo, not every puzzle', () {
    var run = StormRun(longPuzzle('a')).reply().attempt(move('h2h3'), _at(0));
    expect((run.combo, run.score, run.isPuzzleOver), (1, 0, false));
    run = run.reply().attempt(_solution, _at(3));
    expect((run.combo, run.score, run.moves, run.isPuzzleOver), (2, 1, 2, true));
    expect(run.results.single.time, const Duration(seconds: 3));
  });

  test('a mistake costs time, the combo and the puzzle', () {
    var run = _solve(3).attempt(_wrong, _at(5));
    expect((run.combo, run.bestCombo, run.errors, run.moves), (0, 3, 1, 4));
    expect(run.timeLeft(_at(5)), const Duration(seconds: 165));
    expect((run.score, run.results.last.isSolved, run.isPuzzleOver), (3, false, true));
    expect(run.attempt(_solution, _at(6)), same(run), reason: 'there is no second try');
    run = run.next(shortPuzzle('n', rating: 1500), _at(6)).reply().attempt(_solution, _at(7));
    expect((run.score, run.combo, run.highest), (4, 1, 1500));
    expect(run.accuracy, 4 / 5);
  });

  test('a mistake with little time left ends the run', () {
    final run = _solve(1).attempt(_wrong, _at(175));
    expect(run.end, RunEnd.timeUp);
    expect(run.timeLeft(_at(175)), Duration.zero);
    expect(run.results, hasLength(2));
  });

  test('a move that comes too late does not count', () {
    final run = _solve(2).attempt(_solution, _at(180));
    expect(run.end, RunEnd.timeUp);
    expect((run.score, run.moves), (2, 2));
    expect(_solve(2).attempt(_solution, _at(179.9)).score, 3);
  });

  test('ends when the time was up, however late somebody looks', () {
    final run = _solve(2);
    expect(run.tick(_at(179)), same(run));
    final over = run.tick(_at(5000));
    expect(over.end, RunEnd.timeUp);
    expect(over.time, const Duration(minutes: 3));
    expect(over.results.last.isSolved, isFalse, reason: 'the open puzzle was not solved');
    expect((over.errors, over.accuracy), (0, 1.0));
    expect(over.attempt(_solution, _at(5001)), same(over));
    expect(over.next(shortPuzzle('x'), _at(5001)), same(over));
  });

  test('can be stopped, with the time it really took', () {
    final run = _solve(2).stop(RunEnd.stopped, _at(61));
    expect((run.end, run.score), (RunEnd.stopped, 2));
    expect(run.time, const Duration(seconds: 61));
    expect(run.timePerMove, const Duration(milliseconds: 30500));
    expect(run.timePerPuzzle, const Duration(seconds: 61) ~/ 3);
    expect(_solve(2).stop(RunEnd.stopped, _at(500)).end, RunEnd.timeUp);
    final idle = StormRun(shortPuzzle('a'));
    expect(idle.stop(RunEnd.stopped, _at(1)), same(idle), reason: 'it has not begun');
  });

  test('the last puzzle counts when there are no more', () {
    final run = StormRun(shortPuzzle('a'))
        .reply()
        .attempt(_solution, _at(0))
        .stop(RunEnd.outOfPuzzles, _at(0));
    expect((run.end, run.score), (RunEnd.outOfPuzzles, 1));
    expect(run.results, hasLength(1));
    expect(run.timePerPuzzle, Duration.zero);
  });

  test('knows which puzzles took long', () {
    var run = _solve(3);
    run = run
        .attempt(_solution, _at(60))
        .next(shortPuzzle('x'), _at(60))
        .stop(RunEnd.stopped, _at(60));
    expect(run.results.where(run.isSlow).map((it) => it.puzzle.id), ['3']);
  });

  test('there are as many puzzles as on Lichess', () {
    expect(stormSteps.fold(0, (sum, step) => sum + step.count), 137);
  });

  test('a mate that is not in the solution is right too', () {
    final run = StormRun(
      Puzzle.parse('q,1000,6k1/2p2ppp/8/8/8/8/5PPP/Q2R2K1 b - - 0 1,c7c6 d1d8,mateIn1'),
    ).reply().attempt(move('a1a8'), _at(0));
    expect((run.score, run.errors), (1, 0));
  });
}
