import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';

void main() {
  test('every number is another start that follows the rules', () {
    final rows = <String>{};
    for (var number = 0; number < Chess960.count; number++) {
      final position = Chess960.start(number);
      final row = position.fen.split('/').first;
      rows.add(row);
      expect(row.split('')..sort(), 'bbknnqrr'.split(''));
      expect(row.indexOf('b').isEven, isNot(row.lastIndexOf('b').isEven), reason: row);
      expect(row.indexOf('r') < row.indexOf('k'), isTrue, reason: row);
      expect(row.indexOf('k') < row.lastIndexOf('r'), isTrue, reason: row);
      expect(position.castles.castlingRights.size, 4);
      expect(Chess960.numberOf(position), number);
    }
    expect(rows, hasLength(Chess960.count));
  });

  test('the numbers are the usual ones', () {
    for (final (number, row) in [(0, 'bbqnnrkr'), (518, 'rnbqkbnr'), (959, 'rkrnnqbb')]) {
      expect(Chess960.start(number).fen, startsWith('$row/'));
    }
    expect(Chess960.start(Chess960.ordinary).fen, Chess.initial.fen);
    expect(
      Chess960.numberOf(Chess960.start(1).play(const NormalMove(from: Square.a2, to: Square.a3))),
      isNull,
    );
    expect(() => Chess960.start(960), throwsRangeError);
  });

  test('a game with castling can be written and read', () {
    // The king is on f1, next to where it castles to.
    final start = Chess.fromSetup(
      Setup.parseFen('4k3/8/8/8/8/8/8/R4K1R w HA - 0 1'),
      ignoreImpossibleCheck: true,
    );
    expect(start.castlesAsInChess960, isTrue);
    expect(Chess.initial.castlesAsInChess960, isFalse);
    final game = Game(start).play(const NormalMove(from: Square.f1, to: Square.h1));
    expect(game.moves.single.san, 'O-O');
    expect(game.position.board.kingOf(Side.white), Square.g1);
    final pgn = writePgn(game);
    expect(pgn, contains('[Variant "Chess960"]'));
    expect(readGame(pgn).game.toEnd().position.fen, game.position.fen);
  });

  test('the other side can move only if nobody is in check', () {
    expect(Chess.initial.withOtherTurn?.turn, Side.black);
    final check = Chess.fromSetup(Setup.parseFen('4k3/8/8/8/8/8/8/4RK2 b - - 0 1'));
    expect(check.withOtherTurn, isNull);
    final afterE4 = Chess.initial.play(const NormalMove(from: Square.e2, to: Square.e4));
    expect(afterE4.withOtherTurn?.epSquare, isNull);
  });
}
