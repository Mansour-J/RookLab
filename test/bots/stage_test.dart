import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/bots/stage.dart';

import '../support/chess.dart';

Stage _after(List<String> moves, [String? fen]) =>
    Stage.after(fen == null ? Chess.initial : positionFrom(fen), moves.map(move));

void main() {
  test('there are as many moves as the rules allow', () {
    for (final (fen, count) in [
      (kInitialFEN, 20),
      // Castling, taking en passant and all kinds of promotion.
      ('r3k2r/p1ppqpb1/bn2pnp1/3PN3/1p2P3/2N2Q1p/PPPBBPPP/R3K2R w KQkq - 0 1', 48),
      ('8/2p5/3p4/KP5r/1R3p1k/8/4P1P1/8 w - - 0 1', 14),
      ('rnbq1k1r/pp1Pbppp/2p5/8/2B5/8/PPP1NnPP/RNBQK2R w KQ - 1 8', 44),
    ]) {
      expect(candidatesIn(positionFrom(fen)), hasLength(count), reason: fen);
    }
  });

  test('a move knows what it takes, and where the king goes when it castles', () {
    final castling = _after(['e1h1'], 'r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1');
    expect(castling.last, isA<Candidate>().having((it) => it.to, 'to', Square.g1));
    expect(castling.last!.taken, isNull);
    expect((castling.hasCastled(Side.white), castling.hasCastled(Side.black)), (true, false));

    final enPassant = _after(['e2e4', 'a7a6', 'e4e5', 'd7d5', 'e5d6']).last!;
    expect((enPassant.taken, enPassant.isEnPassant), (Role.pawn, true));
  });

  test('what stands where nothing has moved to has never moved', () {
    final stage = _after(knightsOutAndBack);
    expect(stage.position.board, Chess.initial.board);
    expect(stage.visited.squares, [Square.g1, Square.f3, Square.f6, Square.g8]);
  });

  test('the third repetition is a draw, and so is having too little to win', () {
    expect(_after(knightsOutAndBack).isDraw, isFalse);
    expect(_after([...knightsOutAndBack, ...knightsOutAndBack]).isDraw, isTrue);
    expect(Stage(positionFrom('8/8/4k3/8/8/3NK3/8/8 w - - 0 1')).isDraw, isTrue);
    expect(Stage(positionFrom('8/8/4k3/8/8/3RK3/8/8 w - - 99 80')).isDraw, isFalse);
    expect(Stage(positionFrom('8/8/4k3/8/8/3RK3/8/8 w - - 100 80')).isDraw, isTrue);
  });
}
