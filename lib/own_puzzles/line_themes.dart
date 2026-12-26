import 'package:dartchess/dartchess.dart';
import 'package:rooklab/insights/tactics.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/own_puzzles/own_puzzle.dart';
import 'package:rooklab/own_puzzles/solver_choice.dart';
import 'package:rooklab/training/puzzles.dart';

bool isCapture(Position position, Move move) =>
    position.play(move).board.occupied.size < position.board.occupied.size;

/// What the puzzle with this [line] is about. A fork that comes only with the third move is a fork too, so
/// all moves of the solver count.
///
/// The [mate] is how many moves it takes, if there is one. The [previous] move is that of the other side.
Set<PuzzleTheme> themesOf(
  Position start,
  List<Move> line, {
  required int? mate,
  ReviewedMove? previous,
}) {
  final themes = <PuzzleTheme>{?_mates[mate]};
  var position = start;
  for (final (index, move) in line.indexed) {
    if (index.isEven) {
      if (tacticOf(position, move)?.tactic case final tactic?) themes.add(_tactics[tactic]!);
      if (move is NormalMove && move.promotion != null) themes.add(PuzzleTheme.promotion);
    }
    position = position.play(move);
  }
  if (mate == null && _takesLoosePiece(start, line, previous)) themes.add(PuzzleTheme.hangingPiece);
  if (_isSacrifice(start, line)) themes.add(PuzzleTheme.sacrifice);
  if (!isCapture(start, line.first) && !start.play(line.first).isCheck) {
    themes.add(PuzzleTheme.quietMove);
  }
  if (_isEndgame(start.board)) themes.add(PuzzleTheme.endgame);
  return themes;
}

const _mates = {1: PuzzleTheme.mateIn1, 2: PuzzleTheme.mateIn2, 3: PuzzleTheme.mateIn3};

const _tactics = {
  Tactic.fork: PuzzleTheme.fork,
  Tactic.pin: PuzzleTheme.pin,
  Tactic.skewer: PuzzleTheme.skewer,
  Tactic.discoveredAttack: PuzzleTheme.discoveredAttack,
};

/// Whether the first move takes a piece that nothing protects, and that was not a part of an exchange.
bool _takesLoosePiece(Position start, List<Move> line, ReviewedMove? previous) {
  final target = line.first.to;
  final board = start.board;
  final taken = board.roleAt(target);
  // Castling moves the king onto the rook.
  if (taken == null || taken == Role.pawn || board.sideAt(target) == start.turn) return false;
  if (board.attacksTo(target, start.turn.opposite).isNotEmpty) return false;
  if (previous != null && previous.node.move.to == target) {
    final before = previous.positionBefore.board.roleAt(target);
    if (before != null && valueOf(before) >= valueOf(taken)) return false;
  }
  // It was no gift if the solver then loses more.
  return line.length < 3 ||
      materialWon(start.play(line.first), line.sublist(1, 3), start.turn) >= 0;
}

/// Whether the solver gives up at least a piece on the way, once the other side has taken it.
bool _isSacrifice(Position start, List<Move> line) {
  for (var end = 2; end <= line.length; end += 2) {
    if (materialWon(start, line.take(end), start.turn) <= -3) return true;
  }
  return false;
}

/// Without queens, and with no more than two rooks and two other pieces between them for each side.
bool _isEndgame(Board board) =>
    board.queens.isEmpty &&
    [
          for (final square in board.occupied.diff(board.pawns).diff(board.kings).squares)
            valueOf(board.roleAt(square)!),
        ].fold(0, (a, b) => a + b) <=
        26;

/// Long lines are hard, and so are moves whose point does not show at once.
PuzzleDifficulty difficultyOf(Position start, List<Move> line, Set<PuzzleTheme> themes) {
  const hidden = {PuzzleTheme.pin, PuzzleTheme.skewer, PuzzleTheme.discoveredAttack};
  final points =
      (line.length ~/ 2).clamp(0, 3) +
      (themes.contains(PuzzleTheme.quietMove) ? 1 : 0) +
      (themes.contains(PuzzleTheme.sacrifice) ? 1 : 0) +
      (themes.any(hidden.contains) ? 1 : 0);
  return switch (points) {
    < 2 => PuzzleDifficulty.easy,
    2 => PuzzleDifficulty.medium,
    _ => PuzzleDifficulty.hard,
  };
}
