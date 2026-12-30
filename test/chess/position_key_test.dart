import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/position_key.dart';

Position _after(String moves) {
  Position position = Chess.initial;
  for (final san in moves.split(' ')) {
    position = position.play(position.parseSan(san)!);
  }
  return position;
}

int _keyOf(String fen) => positionKey(Chess.fromSetup(Setup.parseFen(fen)));

void main() {
  test('is the same however a position was reached', () {
    expect(positionKey(_after('d4 Nf6 c4 e6 Nf3')), positionKey(_after('Nf3 Nf6 c4 e6 d4')));
    expect(positionKey(_after('Nf3 Nf6 Ng1 Ng8')), positionKey(Chess.initial));
  });

  test('differs with the side to move, the rights to castle, and a capture en passant', () {
    const rooks = 'r3k2r/8/8/8/8/8/8/R3K2R';
    final keys = {
      for (final rest in ['w KQkq', 'b KQkq', 'w KQ', 'w -']) _keyOf('$rooks $rest - 0 1'),
    };
    expect(keys, hasLength(4));
    const pawns = '4k3/8/8/3pP3/8/8/8/4K3 w -';
    expect(_keyOf('$pawns d6 0 2'), isNot(_keyOf('$pawns - 0 2')));
  });

  test('takes no notice of an en passant square that nobody can use', () {
    const start = 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq';
    expect(_keyOf('$start e3 0 1'), _keyOf('$start - 0 1'));
  });

  test('is written to a file, so it must never change', () {
    expect(positionKey(Chess.initial), -1777514259035056900);
  });

  test('moves can be written as a number and read again', () {
    for (final move in [
      const NormalMove(from: Square.a1, to: Square.h8),
      const NormalMove(from: Square.h8, to: Square.a1),
      const NormalMove(from: Square.a1, to: Square.a1),
      for (final role in [Role.knight, Role.bishop, Role.rook, Role.queen])
        NormalMove(from: Square.b7, to: Square.a8, promotion: role),
    ]) {
      expect(readMove(writeMove(move)), move);
    }
  });
}
