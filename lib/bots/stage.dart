import 'package:dartchess/dartchess.dart';

/// A legal move, and what it does.
final class Candidate {
  const Candidate(
    this.move,
    this.role, {
    this.taken,
    this.isEnPassant = false,
    this.isCastling = false,
  });

  /// As dartchess has it: castling moves the king onto the rook.
  final NormalMove move;

  /// The piece that moves.
  final Role role;

  /// The piece that is taken, if any.
  final Role? taken;

  final bool isEnPassant;
  final bool isCastling;

  /// Where the piece ends up, also after castling.
  Square get to => isCastling
      ? Square.fromCoords(move.to > move.from ? File.g : File.c, move.from.rank)
      : move.to;

  Role? get promotion => move.promotion;
}

/// What a pawn can become, the best first.
const _promotions = [Role.queen, Role.rook, Role.bishop, Role.knight];

/// All legal moves in [position].
List<Candidate> candidatesIn(Position position) {
  final board = position.board;
  final own = board.bySide(position.turn);
  final candidates = <Candidate>[];
  for (final MapEntry(key: from, value: targets) in position.legalMoves.entries) {
    if (targets.isEmpty) continue;
    final role = board.roleAt(from)!;
    for (var left = targets; left.isNotEmpty; left = left.withoutFirst()) {
      final to = left.first!;
      if (role == Role.pawn && SquareSet.backranks.has(to)) {
        final taken = board.roleAt(to);
        for (final promotion in _promotions) {
          final move = NormalMove(from: from, to: to, promotion: promotion);
          candidates.add(Candidate(move, role, taken: taken));
        }
      } else {
        final isEnPassant = role == Role.pawn && to == position.epSquare;
        final isCastling = own.has(to);
        candidates.add(
          Candidate(
            NormalMove(from: from, to: to),
            role,
            taken: isCastling ? null : (isEnPassant ? Role.pawn : board.roleAt(to)),
            isEnPassant: isEnPassant,
            isCastling: isCastling,
          ),
        );
      }
    }
  }
  return candidates;
}

/// A position, and how the game got there. The programs of the past ask for more of that than a [Position]
/// knows.
final class Stage {
  Stage(this.position)
    : before = null,
      last = null,
      visited = SquareSet.empty,
      _castled = const (white: false, black: false);

  Stage._(this.position, this.before, this.last, this.visited, this._castled);

  /// Where a game stands after [moves].
  factory Stage.after(Position start, Iterable<Move> moves) =>
      moves.fold(Stage(start), (stage, move) {
        final wanted = stage.position.normalizeMove(move);
        return stage.play(stage.moves.firstWhere((candidate) => candidate.move == wanted));
      });

  final Position position;
  final Stage? before;

  /// The move that led here.
  final Candidate? last;

  /// The squares that a piece has moved to. What stands on any other square has never moved.
  final SquareSet visited;

  final ({bool white, bool black}) _castled;

  bool hasCastled(Side side) => side == Side.white ? _castled.white : _castled.black;

  late final List<Candidate> moves = candidatesIn(position);

  Stage play(Candidate candidate) {
    final isWhite = position.turn == Side.white;
    return Stage._(
      position.playUnchecked(candidate.move),
      this,
      candidate,
      visited.withSquare(candidate.to),
      candidate.isCastling
          ? (white: _castled.white || isWhite, black: _castled.black || !isWhite)
          : _castled,
    );
  }

  /// Whether the rules make this a draw, other than by stalemate. A position that is there for the third time
  /// counts too, even though a player would have to claim that.
  bool get isDraw =>
      position.halfmoves >= 100 ||
      position.board.occupied.size <= 4 && position.isInsufficientMaterial ||
      // It takes eight moves to get somewhere for the third time.
      position.halfmoves >= 8 && _timesSeen >= 3;

  int get _timesSeen {
    var count = 1;
    var stage = this;
    // It is the turn of the same side only after every other move.
    for (var left = position.halfmoves; left >= 2; left -= 2) {
      final earlier = stage.before?.before;
      if (earlier == null) break;
      stage = earlier;
      final Position(:board, :castles, :epSquare) = stage.position;
      if (board == position.board && castles == position.castles && epSquare == position.epSquare) {
        count++;
      }
    }
    return count;
  }
}
