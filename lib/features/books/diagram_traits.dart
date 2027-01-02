import 'package:dartchess/dartchess.dart';
import 'package:rooklab/documents/diagram.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_finder.dart';

/// How far the game is in which a position could be.
enum DiagramPhase { opening, middlegame, ending }

/// What one can look for in the positions of a book. All of it can be seen on the board without any moves.
enum DiagramTheme {
  castledOpposite,
  openFile,
  doubledPawn,
  isolatedPawn,
  passedPawn,
  backwardPawn,
  oppositeBishops,
  bishopPair,
  unequalPieces,
  pawnEnding,
  rookEnding,
  minorEnding,
  queenEnding,
}

typedef DiagramTraits = ({DiagramPhase phase, Set<DiagramTheme> themes});

/// What can be said about a [diagram]. Where a piece was not recognised, the themes that need a legal position are left
/// out.
DiagramTraits traitsOf(Diagram diagram) {
  final board = diagram.board;
  final phase = phaseOf(board);
  final position = diagram.position;
  final finder = position == null ? null : MarkFinder(position);
  bool has(MarkKind kind) => finder?.find(kind).isNotEmpty ?? false;
  return (
    phase: phase,
    themes: {
      if (phase != DiagramPhase.ending && _hasCastledOpposite(board)) DiagramTheme.castledOpposite,
      if (_hasOpenFile(board)) DiagramTheme.openFile,
      if (Side.values.any((side) => _hasDoubledPawn(board.piecesOf(side, Role.pawn))))
        DiagramTheme.doubledPawn,
      if (has(MarkKind.isolatedPawn)) DiagramTheme.isolatedPawn,
      if (has(MarkKind.passedPawn)) DiagramTheme.passedPawn,
      if (has(MarkKind.backwardPawn)) DiagramTheme.backwardPawn,
      if (_hasOppositeBishops(board)) DiagramTheme.oppositeBishops,
      if (_hasPair(board, Side.white) != _hasPair(board, Side.black)) DiagramTheme.bishopPair,
      if (_hasUnequalPieces(board)) DiagramTheme.unequalPieces,
      ?_endingOf(board),
    },
  );
}

/// What a piece is worth, without pawns and kings.
const _values = {Role.queen: 9, Role.rook: 5, Role.bishop: 3, Role.knight: 3};

/// As much as both sides have at the end of a game at most: two rooks and a bishop, or a queen and a knight.
const _endingValue = 26;

/// From how many knights and bishops at home on people are still in the opening.
const _atHome = 4;

DiagramPhase phaseOf(Board board) {
  var value = 0;
  for (final MapEntry(key: role, value: worth) in _values.entries) {
    value += (board.byRole(role)).size * worth;
  }
  if (value <= _endingValue) return DiagramPhase.ending;
  final atHome = Board.standard.pieces.where(
    (it) =>
        (it.$2.role == Role.knight || it.$2.role == Role.bishop) && board.pieceAt(it.$1) == it.$2,
  );
  return atHome.length >= _atHome ? DiagramPhase.opening : DiagramPhase.middlegame;
}

bool _hasCastledOpposite(Board board) {
  bool? isOnKingside(Side side) {
    final king = board.kingOf(side);
    final ranks = side == Side.white
        ? const [Rank.first, Rank.second]
        : const [Rank.eighth, Rank.seventh];
    if (king == null || !ranks.contains(king.rank)) return null;
    return switch (king.file) {
      File.a || File.b || File.c => false,
      File.f || File.g || File.h => true,
      _ => null,
    };
  }

  final white = isOnKingside(Side.white);
  final black = isOnKingside(Side.black);
  return white != null && black != null && white != black;
}

bool _hasOpenFile(Board board) =>
    board.rooks.isNotEmpty &&
    board.pawns.isNotEmpty &&
    File.values.any((file) => (board.pawns & SquareSet.fromFile(file)).isEmpty);

bool _hasDoubledPawn(SquareSet pawns) =>
    File.values.any((file) => (pawns & SquareSet.fromFile(file)).size > 1);

bool _hasOppositeBishops(Board board) {
  final white = board.piecesOf(Side.white, Role.bishop);
  final black = board.piecesOf(Side.black, Role.bishop);
  return white.size == 1 &&
      black.size == 1 &&
      SquareSet.lightSquares.has(white.first!) != SquareSet.lightSquares.has(black.first!);
}

bool _hasPair(Board board, Side side) {
  final bishops = board.piecesOf(side, Role.bishop);
  return (bishops & SquareSet.lightSquares).isNotEmpty &&
      (bishops & SquareSet.darkSquares).isNotEmpty;
}

/// Whether each side has more of something than the other one, such as a rook against a bishop and a knight.
bool _hasUnequalPieces(Board board) {
  final differences = [
    for (final role in _values.keys)
      board.piecesOf(Side.white, role).size - board.piecesOf(Side.black, role).size,
  ];
  return differences.any((it) => it > 0) && differences.any((it) => it < 0);
}

DiagramTheme? _endingOf(Board board) {
  if (board.pawns.isEmpty && board.occupied.size < 3) return null;
  final minor = board.bishops | board.knights;
  return switch ((board.queens.isNotEmpty, board.rooks.isNotEmpty, minor.isNotEmpty)) {
    (false, false, false) => DiagramTheme.pawnEnding,
    (false, true, false) => DiagramTheme.rookEnding,
    (false, false, true) => DiagramTheme.minorEnding,
    (true, false, false) => DiagramTheme.queenEnding,
    _ => null,
  };
}
