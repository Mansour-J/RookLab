// Follows the Sargon of Morlock, copyright (c) 2021 Henning Rohde, under the MIT licence:
// https://github.com/herohde/morlock/tree/main/cmd/sargon
import 'package:dartchess/dartchess.dart';
import 'package:rooklab/bots/attackers.dart';
import 'package:rooklab/bots/look_ahead.dart';
import 'package:rooklab/bots/stage.dart';

/// The program that Dan and Kathe Spracklen wrote for home computers, and published as a book in 1978. In
/// that year it won the first tournament for them.
///
/// It looks at all moves, and one further if that ends in check. Then it adds up material, what could be
/// won or lost by exchanges, and how many squares each side controls.
final class Sargon extends LookAhead {
  Sargon(super.random);

  /// How much more of the board the side to move controlled before it began to think.
  late int _controlAtStart;
  late Side _side;

  @override
  Move pick(Stage stage, {required int depth}) {
    if (_opening(stage) case final move?) return move;
    prepare(stage);
    return super.pick(stage, depth: depth);
  }

  /// Has to be called before [search] or [judge].
  void prepare(Stage stage) {
    _side = stage.position.turn;
    _controlAtStart = boardControl(stage, Attackers(stage.position.board));
  }

  /// The first move comes from a tiny book.
  Move? _opening(Stage stage) {
    if (stage.position == Chess.initial) {
      return random.nextBool() ? _push(Square.e2, Square.e4) : _push(Square.d2, Square.d4);
    }
    if (stage.before?.position != Chess.initial) return null;
    final Candidate(:role, :to) = stage.last!;
    return role == Role.pawn && const [File.a, File.b, File.c, File.e].contains(to.file)
        ? _push(Square.e7, Square.e5)
        : _push(Square.d7, Square.d5);
  }

  static Move _push(Square from, Square to) => NormalMove(from: from, to: to);

  @override
  List<Candidate> choose(Stage stage) => [
    for (final move in super.choose(stage))
      if (move.promotion == null || move.promotion == Role.queen) move,
  ];

  @override
  double judge(Stage stage, double low, double high) {
    if (!stage.position.isCheck) return _pointsOf(stage);
    if (stage.moves.isEmpty) return LookAhead.withoutMoves(stage, 0);
    var best = low;
    for (final move in super.choose(stage)) {
      final next = stage.play(move);
      final value = next.isDraw ? 0.0 : -_pointsOf(next);
      if (value > best) best = value;
      if (best >= high) break;
    }
    return best;
  }

  double _pointsOf(Stage stage) =>
      valueOf(
            stage,
            controlAtStart: stage.position.turn == _side ? _controlAtStart : -_controlAtStart,
            // The last digit makes a difference only between positions that are equally good.
          ) *
          10 +
      random.nextInt(10);

  /// What the position is worth to the side to move, in hundredths of a point. A pawn is four points.
  static double valueOf(Stage stage, {int controlAtStart = 0}) {
    final attackers = Attackers(stage.position.board);
    final control = boardControl(stage, attackers);
    final (:value, :isMovedPieceLost) = material(stage, attackers);
    final gained = isMovedPieceLost ? 0 : (control - controlAtStart).clamp(-6, 6);
    return value * 400 + gained * 100 + control;
  }

  /// How much more material the side to move has, with what it can take. The other side threatens something
  /// too, but only the second best of that counts, because the best can still be saved.
  static ({double value, bool isMovedPieceLost}) material(Stage stage, Attackers attackers) {
    final Position(:board, :turn) = stage.position;
    var difference = 0;
    var loss = 0;
    var isMovedPieceLost = false;
    var win = 0;
    var secondWin = 0;
    for (var index = 0; index < 64; index++) {
      // From h1 to a8, because the order makes a difference.
      final square = Square(index ^ 7);
      final piece = board.pieceAt(square);
      if (piece == null || piece.role == Role.king) continue;
      final isOwn = piece.color == turn;
      difference += isOwn ? LookAhead.valueOf(piece.role) : -LookAhead.valueOf(piece.role);
      // From the view of the side that has just moved.
      final value = isOwn ? -attackers.exchangeOn(square) : attackers.exchangeOn(square);
      if (value < loss) {
        loss = value;
        isMovedPieceLost = isMovedPieceLost || stage.last?.to == square;
      } else if (value > win) {
        secondWin = win;
        win = value;
      } else if (value > secondWin) {
        secondWin = value;
      }
    }
    if (isMovedPieceLost) {
      // It has no time to win something else.
      secondWin = 0;
    }
    return (
      value:
          difference -
          (loss < 0 ? 2.0 * loss + 1 : 0) -
          (secondWin > 0 ? (2 * secondWin - 1) / 2 : 0),
      isMovedPieceLost: isMovedPieceLost,
    );
  }

  /// How much more of the board the side to move controls, and how much better it is developed.
  static int boardControl(Stage stage, Attackers attackers) {
    final side = stage.position.turn;
    return development(stage, side) -
        development(stage, side.opposite) +
        attackers.countOf(side) -
        attackers.countOf(side.opposite);
  }

  /// Knights and bishops should move, rooks and the queen not too soon, and the king should castle.
  static int development(Stage stage, Side side) {
    final board = stage.position.board;
    final own = board.bySide(side);
    final moved = own & stage.visited;
    var points = -2 * (own.diff(moved) & (board.knights | board.bishops)).size;
    if (stage.position.fullmoves < 7) points -= 2 * (moved & board.rooksAndQueens).size;
    if (stage.hasCastled(side)) return points + 6;
    return (moved & board.kings).isEmpty ? points : points - 2;
  }
}
