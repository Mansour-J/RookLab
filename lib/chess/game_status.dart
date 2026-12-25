import 'package:dartchess/dartchess.dart';

/// Why a game has ended.
///
/// Article numbers refer to the FIDE Laws of Chess.
enum GameEnding {
  checkmate,
  stalemate,

  /// Neither side has the pieces to give mate, whatever the moves (5.2.2).
  ///
  /// Decided by counting material. Positions that are dead for another reason, such as a fully
  /// blocked pawn chain, are not detected.
  insufficientMaterial,

  /// The same position occurred five times (9.6.1).
  fivefoldRepetition,

  /// Both sides made 75 moves without a capture or a pawn move (9.6.2).
  seventyFiveMoveRule,
}

/// A draw the player to move may claim. The game goes on until somebody does.
enum DrawClaim {
  /// The same position occurred three times (9.2).
  threefoldRepetition,

  /// Both sides made 50 moves without a capture or a pawn move (9.3).
  fiftyMoveRule,
}

/// Whether a game is still going on, and if not, how it ended.
///
/// dartchess answers everything that follows from a single position. Repetition and the move-count
/// rules depend on how the position was reached, which dartchess leaves to its callers, so they are
/// decided here.
sealed class GameStatus {
  const GameStatus();

  /// The status after the last of [positions].
  ///
  /// [positions] must hold every position of the game in order, starting position included.
  factory GameStatus.of(List<Position> positions) {
    final current = positions.last;

    // Checkmate comes first: mate on the move that completes the 75-move count still wins.
    if (current.isCheckmate) {
      return GameOver(GameEnding.checkmate, winner: current.turn.opposite);
    }
    if (current.isStalemate) return const GameOver(GameEnding.stalemate);
    if (current.isInsufficientMaterial) return const GameOver(GameEnding.insufficientMaterial);

    final occurrences = _occurrencesOfLast(positions);
    if (occurrences >= 5) return const GameOver(GameEnding.fivefoldRepetition);
    if (current.halfmoves >= 150) return const GameOver(GameEnding.seventyFiveMoveRule);

    return GameOngoing(
      turn: current.turn,
      isCheck: current.isCheck,
      drawClaims: {
        if (occurrences >= 3) DrawClaim.threefoldRepetition,
        if (current.halfmoves >= 100) DrawClaim.fiftyMoveRule,
      },
    );
  }
}

final class GameOngoing extends GameStatus {
  const GameOngoing({required this.turn, required this.isCheck, this.drawClaims = const {}});

  final Side turn;
  final bool isCheck;
  final Set<DrawClaim> drawClaims;
}

final class GameOver extends GameStatus {
  const GameOver(this.ending, {this.winner});

  final GameEnding ending;

  /// Null for a draw.
  final Side? winner;
}

int _occurrencesOfLast(List<Position> positions) {
  final current = positions.last;
  // Captures and pawn moves cannot be undone, so nothing before the last one can repeat.
  return positions.reversed
      .take(current.halfmoves + 1)
      .where((position) => _isSamePosition(position, current))
      .length;
}

/// Whether two positions are the same under article 9.2.3: same player to move, same pieces on the
/// same squares, and the same moves available, including castling and en passant.
bool _isSamePosition(Position a, Position b) =>
    a.turn == b.turn &&
    a.board == b.board &&
    a.castles.castlingRights == b.castles.castlingRights &&
    a.epSquareOf(EnPassantMode.legal) == b.epSquareOf(EnPassantMode.legal);
