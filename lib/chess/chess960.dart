import 'package:dartchess/dartchess.dart';

/// Chess960, which Bobby Fischer invented: the pieces behind the pawns start in one of 960 orders. The
/// other rules stay the same.
abstract final class Chess960 {
  static const count = 960;

  /// The number of the order in which ordinary chess starts.
  static const ordinary = 518;

  /// Where the knights go among the five squares that are left for them.
  static const _knights = [
    (0, 1), (0, 2), (0, 3), (0, 4), (1, 2), //
    (1, 3), (1, 4), (2, 3), (2, 4), (3, 4),
  ];

  /// The start with this [number], from 0 to 959, in the order that everybody uses.
  static Position start(int number) {
    RangeError.checkValueInInterval(number, 0, count - 1, 'number');
    final row = List.filled(8, '');
    void placeFree(int index, String piece) {
      final free = [
        for (var file = 0; file < 8; file++)
          if (row[file].isEmpty) file,
      ];
      row[free[index]] = piece;
    }

    var rest = number;
    row[2 * (rest % 4) + 1] = 'b';
    rest ~/= 4;
    row[2 * (rest % 4)] = 'b';
    rest ~/= 4;
    placeFree(rest % 6, 'q');
    final (first, second) = _knights[rest ~/ 6];
    // The second goes first, so that the first still counts the same squares.
    placeFree(second, 'n');
    placeFree(first, 'n');
    // The king is between the rooks.
    for (final piece in ['r', 'k', 'r']) {
      placeFree(0, piece);
    }
    final pieces = row.join();
    return Chess.fromSetup(
      Setup.parseFen('$pieces/pppppppp/8/8/8/8/PPPPPPPP/${pieces.toUpperCase()} w KQkq - 0 1'),
    );
  }

  /// The number of the start that [position] is, or null if it is none.
  static int? numberOf(Position position) {
    final fen = position.fen;
    if (!fen.contains('/pppppppp/8/8/8/8/PPPPPPPP/')) return null;
    return _numbers[fen];
  }

  static final _numbers = {
    for (var number = 0; number < count; number++) start(number).fen: number,
  };
}

extension Chess960Position on Position {
  /// Whether a side can castle from squares that kings and rooks do not start on in ordinary chess.
  bool get castlesAsInChess960 => castles.castlingRights.squares.any((rook) {
    final king = board.kingOf(rook.rank == Rank.first ? Side.white : Side.black);
    return king?.file != File.e || (rook.file != File.a && rook.file != File.h);
  });

  /// The same position with the other side to move, or null if there is none: the side to move may be in
  /// check, or the other side has no moves.
  Position? get withOtherTurn {
    if (isCheck) return null;
    final other = copyWith(turn: turn.opposite, epSquare: null);
    return other.hasSomeLegalMoves ? other : null;
  }
}
