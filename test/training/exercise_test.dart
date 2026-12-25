import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/training/exercise.dart';

import '../support/chess.dart';

Exercise _exercise(String line, {Side side = Side.white, bool acceptsAnyMate = false}) => Exercise(
  Chess.initial,
  line: line.split(' ').map(move).toList(),
  side: side,
  acceptsAnyMate: acceptsAnyMate,
);

void main() {
  test('goes back and forth until the line is done', () {
    var exercise = _exercise('e2e4 e7e5 g1f3');
    expect(exercise.isUsersTurn, isTrue);
    exercise = exercise.attempt(move('e2e4'));
    expect(exercise.isUsersTurn, isFalse);
    expect(exercise.isAnswerDue, isTrue);
    exercise = exercise.answer();
    expect(exercise.isUsersTurn, isTrue);
    exercise = exercise.attempt(move('g1f3'));
    expect(exercise.isDone, isTrue);
    expect(exercise.isAnswerDue, isFalse);
    expect(exercise.hasFailed, isFalse);
  });

  test('the other side can begin', () {
    final exercise = _exercise('e2e4 e7e5', side: Side.black);
    expect(exercise.isAnswerDue, isTrue);
    expect(exercise.answer().isUsersTurn, isTrue);
  });

  test('shows a wrong move until it is taken back, and does not forget it', () {
    var exercise = _exercise('e2e4 e7e5 g1f3').attempt(move('d2d4'));
    expect(exercise.shown.moves.single.san, 'd4');
    expect(exercise.game.moves, isEmpty);
    expect(exercise.isUsersTurn, isFalse);
    expect(exercise.isAnswerDue, isFalse);
    exercise = exercise.takeBack();
    expect(exercise.shown.moves, isEmpty);
    exercise = exercise.attempt(move('e2e4')).answer().attempt(move('g1f3'));
    expect(exercise.isDone, isTrue);
    expect(exercise.hasFailed, isTrue);
  });

  test('a move that is shown counts as not found', () {
    final exercise = _exercise('e2e4 e7e5 g1f3').attempt(move('d2d4')).reveal();
    expect(exercise.shown.moves.single.san, 'e4');
    expect(exercise.hasFailed, isTrue);
    expect(exercise.isAnswerDue, isTrue);
  });

  test('another mate is as good, where that is so', () {
    final position = gameFrom('6k1/5ppp/8/8/8/8/5PPP/Q2R2K1 w - - 0 1').position;
    Exercise mate({required bool acceptsAnyMate}) => Exercise(
      position,
      line: [move('d1d8')],
      side: Side.white,
      acceptsAnyMate: acceptsAnyMate,
    ).attempt(move('a1a8'));
    expect(mate(acceptsAnyMate: true).isDone, isTrue);
    expect(mate(acceptsAnyMate: true).hasFailed, isFalse);
    expect(mate(acceptsAnyMate: false).wrong, isNotNull);
  });

  test('castling can be played either way', () {
    final exercise = Exercise(
      gameFrom('4k3/8/8/8/8/8/8/4K2R w K - 0 1').position,
      line: [move('e1g1')],
      side: Side.white,
    );
    expect(exercise.attempt(move('e1h1')).isDone, isTrue);
  });
}
