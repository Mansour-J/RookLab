import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game_text.dart';

/// A position that is being set up. Until it is finished it may be impossible, for example without
/// kings.
final class PositionDraft {
  const PositionDraft({
    required this.board,
    this.turn = Side.white,
    this.castling = SquareSet.empty,
    this.enPassant,
  });

  PositionDraft.of(Position position)
    : this(
        board: position.board,
        turn: position.turn,
        castling: position.castles.castlingRights,
        enPassant: position.epSquareOf(EnPassantMode.legal),
      );

  /// The [setup] need not be possible.
  PositionDraft.from(Setup setup)
    : this(board: setup.board, turn: setup.turn, castling: setup.castlingRights);

  static const empty = PositionDraft(board: Board.empty);

  final Board board;
  final Side turn;

  /// The rooks with which a side can still castle.
  final SquareSet castling;

  /// The square behind a pawn that has just moved two steps.
  final Square? enPassant;

  /// Puts [piece] on [square], or takes away what is there. Afterwards nobody knows any more what the
  /// last move was.
  PositionDraft put(Square square, Piece? piece) =>
      _on(piece == null ? board.removePieceAt(square) : board.setPieceAt(square, piece));

  PositionDraft move(Square from, Square to) {
    final piece = board.pieceAt(from);
    if (piece == null || from == to) return this;
    return _on(board.removePieceAt(from).setPieceAt(to, piece));
  }

  PositionDraft withTurn(Side turn) => PositionDraft(board: board, turn: turn, castling: castling);

  PositionDraft withCastling(Square rook, {required bool isAllowed}) => PositionDraft(
    board: board,
    turn: turn,
    castling: isAllowed ? castling.withSquare(rook) : castling.withoutSquare(rook),
    enPassant: enPassant,
  );

  /// The same pieces, seen from the other side: what was on a1 is on h8. Whoever could castle there, may.
  PositionDraft turned() {
    final turned = PositionDraft(
      board: Board.empty.withPieces({
        for (final (square, piece) in board.pieces)
          Square(Square.values.length - 1 - square): piece,
      }),
      turn: turn,
    );
    return PositionDraft(
      board: turned.board,
      turn: turn,
      castling: SquareSet.fromSquares(turned.castlingRooks),
    );
  }

  /// The rooks with which castling could still be possible, going by where the pieces are.
  List<Square> get castlingRooks => [
    for (final rook in const [Square.h1, Square.a1, Square.h8, Square.a8])
      if (_isOrdinary(rook)) rook,
    // In Chess960 they can be elsewhere. Those stay as long as they are not moved.
    for (final rook in castling.squares)
      if (!_isOrdinary(rook)) rook,
  ];

  bool _isOrdinary(Square rook) {
    final side = rook.rank == Rank.first ? Side.white : Side.black;
    return board.pieceAt(rook) == Piece(color: side, role: Role.rook) &&
        board.kingOf(side) == (side == Side.white ? Square.e1 : Square.e8);
  }

  /// Without the rights that the new [board] no longer allows.
  PositionDraft _on(Board board) => PositionDraft(
    board: board,
    turn: turn,
    castling: SquareSet.fromSquares([
      for (final rook in castling.squares)
        if (rook.rank == Rank.first ? Side.white : Side.black case final side)
          if (board.pieceAt(rook) == Piece(color: side, role: Role.rook) &&
              board.kingOf(side) == this.board.kingOf(side))
            rook,
    ]),
  );

  /// Throws an [InvalidPosition] if this cannot occur in chess.
  Position finish() => readGame(
    Setup(
      board: board,
      turn: turn,
      castlingRights: castling,
      epSquare: enPassant,
      halfmoves: 0,
      fullmoves: 1,
    ).fen,
  ).game.position;
}
