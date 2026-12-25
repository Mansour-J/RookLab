import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/board/position_draft.dart';

import '../../support/chess.dart';

void main() {
  test('stays the same when nothing is changed', () {
    for (final fen in [
      Chess.initial.fen,
      'rnbqkbnr/ppp1pppp/8/8/3pP3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1',
      '4k3/8/8/8/8/8/8/R4K1R w KQ - 0 1',
    ]) {
      expect(PositionDraft.of(positionFrom(fen)).finish().fen, fen);
    }
  });

  test('castling goes with the king and the rooks', () {
    final start = PositionDraft.of(Chess.initial);
    expect(start.castling.squares, hasLength(4));
    final withoutRook = start.put(Square.h1, null);
    expect(withoutRook.castling.squares, [Square.a1, Square.a8, Square.h8]);
    expect(withoutRook.castlingRooks, [Square.a1, Square.h8, Square.a8]);

    final moved = start.put(Square.e2, null).move(Square.e1, Square.e2);
    expect(moved.castling.squares, [Square.a8, Square.h8]);

    // It can be allowed again, and does not come back by itself.
    final back = moved.move(Square.e2, Square.e1);
    expect(back.castling.squares, [Square.a8, Square.h8]);
    expect(back.castlingRooks, contains(Square.h1));
    expect(back.withCastling(Square.h1, isAllowed: true).castling.has(Square.h1), isTrue);
  });

  test('a change forgets the last move', () {
    const fen = 'rnbqkbnr/ppp1pppp/8/8/3pP3/8/PPPP1PPP/RNBQKBNR b KQkq e3 0 1';
    final draft = PositionDraft.of(positionFrom(fen));
    expect(draft.enPassant, Square.e3);
    expect(draft.put(Square.a2, null).enPassant, isNull);
    expect(draft.withTurn(Side.white).enPassant, isNull);
  });

  test('says what is wrong with it', () {
    Matcher fails(PositionProblem problem) =>
        throwsA(isA<InvalidPosition>().having((it) => it.problem, 'problem', problem));
    expect(PositionDraft.empty.finish, fails(PositionProblem.kings));
    final kings = PositionDraft.empty
        .put(Square.e1, Piece.whiteKing)
        .put(Square.e8, Piece.blackKing);
    expect(kings.finish().fen, '4k3/8/8/8/8/8/8/4K3 w - - 0 1');
    expect(kings.put(Square.a8, Piece.whitePawn).finish, fails(PositionProblem.pawnsOnLastRank));
    expect(kings.put(Square.e4, Piece.whiteRook).finish, fails(PositionProblem.oppositeCheck));
  });
}
