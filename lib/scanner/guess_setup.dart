import 'package:dartchess/dartchess.dart';
import 'package:rooklab/scanner/found_board.dart';

/// The position on a board that was found, as far as a picture can say it. It need not be legal: the user can correct it.
///
/// A side can castle if its king and rook are where they started. When the picture does not say whose turn it is, it is
/// the turn of whoever is in check, and otherwise that of White.
Setup guessSetup(FoundBoard found) {
  final board = found.board;
  return Setup(
    board: board,
    turn: found.turn ?? (_isInCheck(board, Side.black) ? Side.black : Side.white),
    castlingRights: SquareSet.fromSquares([
      for (final (king, rooks, side) in const [
        (Square.e1, [Square.a1, Square.h1], Side.white),
        (Square.e8, [Square.a8, Square.h8], Side.black),
      ])
        if (board.pieceAt(king) == Piece(color: side, role: Role.king))
          for (final rook in rooks)
            if (board.pieceAt(rook) == Piece(color: side, role: Role.rook)) rook,
    ]),
    halfmoves: 0,
    fullmoves: 1,
  );
}

bool _isInCheck(Board board, Side side) {
  final king = board.kingOf(side);
  return king != null && board.attacksTo(king, side.opposite).isNotEmpty;
}
