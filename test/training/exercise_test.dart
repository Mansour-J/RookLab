import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/training/exercise.dart';

import '../support/chess.dart';

Exercise _exercise(
  String line, {
  Side side = Side.white,
  bool acceptsAnyMate = false,
  Map<int, Set<Move>> alternatives = const {},
}) => Exercise(
  Chess.initial,
  line: line.split(' ').map(move).toList(),
  side: side,
  acceptsAnyMate: acceptsAnyMate,
  alternatives: alternatives,
);

/// Black missed `a5a3`, `c1b1` and `a3b2`.
const _missedMate = 'r3k1nr/1b2ppbp/pN1p2p1/q1pP4/1p2PB2/1P1B1N2/P1PQ1PPP/2KR3R b kq - 0 12';

/// White can mate with either rook.
const _backRank = '7k/2p3pp/8/8/8/8/8/RR4K1 w - - 0 1';

const _promotion = '7k/4P1pp/8/8/8/8/8/6K1 w - - 0 1';

/// Whether these moves of the user solve it. After a wrong one they go on.
bool _solves(
  String fen,
  List<String> line,
  List<String> tried, {
  Map<int, Set<Move>> alternatives = const {},
}) {
  final start = positionFrom(fen);
  var exercise = Exercise(
    start,
    line: line.map(move).toList(),
    side: start.turn,
    acceptsAnyMate: true,
    alternatives: alternatives,
  );
  for (final uci in tried) {
    if (exercise.isDone) return false;
    if (exercise.isAnswerDue) exercise = exercise.answer();
    exercise = exercise.attempt(move(uci));
    if (exercise.wrong != null) exercise = exercise.takeBack();
  }
  return exercise.isDone && !exercise.hasFailed;
}

void main() {
  for (final (name, fen, line, tried, isSolved) in [
    ('its own moves', _missedMate, ['a5a3', 'c1b1', 'a3b2'], ['a5a3', 'a3b2'], true),
    ('a wrong move first', _missedMate, ['a5a3', 'c1b1', 'a3b2'], ['a5b6', 'a5a3', 'a3b2'], false),
    ('half of the moves', _missedMate, ['a5a3', 'c1b1', 'a3b2'], ['a5a3'], false),
    ('another mate at the end', _backRank, ['g1f2', 'c7c6', 'a1a8'], ['g1f2', 'b1b8'], true),
    ('a mate at once', _backRank, ['g1f2', 'c7c6', 'a1a8'], ['b1b8'], true),
    ('a move that does not mate', _backRank, ['g1f2', 'c7c6', 'a1a8'], ['g1f2', 'b1b7'], false),
    ('a queen', _promotion, ['e7e8q'], ['e7e8q'], true),
    ('a rook that mates too', _promotion, ['e7e8q'], ['e7e8r'], true),
    ('a knight that does not', _promotion, ['e7e8q'], ['e7e8n'], false),
  ]) {
    test('$name ${isSolved ? 'solves' : 'does not solve'} a puzzle', () {
      expect(_solves(fen, line, tried), isSolved);
    });
  }

  test('a move that is as good solves a puzzle, but only in its place', () {
    bool solves(List<String> tried) => _solves(
      _backRank,
      ['g1f2', 'c7c6', 'a1a8'],
      tried,
      alternatives: {
        0: {move('a1a7')},
        2: {move('b1b7')},
      },
    );
    expect(solves(['a1a7']), isTrue);
    expect(solves(['g1f2', 'b1b7']), isTrue);
    expect(solves(['b1b7']), isFalse);
    expect(solves(['a1a7', 'g1f2']), isFalse);
    expect(solves(['g1h1', 'a1a7']), isFalse);
    // It stays known on the way.
    final exercise = _exercise(
      'e2e4 e7e5 g1f3',
      alternatives: {
        2: {move('b1c3')},
      },
    ).attempt(move('e2e4')).answer().attempt(move('b1c3'));
    expect(exercise.isDone, isTrue);
    expect(exercise.game.moves.last.san, 'Nc3');
  });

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
