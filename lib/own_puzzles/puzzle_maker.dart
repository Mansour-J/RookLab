import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/own_puzzles/line_themes.dart';
import 'package:rooklab/own_puzzles/own_puzzle.dart';
import 'package:rooklab/own_puzzles/solver_choice.dart';

/// Asks the engine about the position after [moves] from [start], and returns the best [lines], or fewer
/// if there are not as many moves. Throws if there is no answer, and then no puzzle is made.
typedef AskEngine = Future<List<EngineLine>> Function(
  Position start,
  List<Move> moves, {
  required int lines,
  required int depth,
});

/// How far the engine looks ahead for a puzzle. A little further than for a whole game, because a puzzle
/// that is wrong is worse than none.
const puzzleDepth = 18;

/// The moves of [side] that let a chance pass, by how many moves had been played before.
///
/// This takes no time, because it only looks at what the engine has said already. Whether there is a
/// puzzle in them is for the [PuzzleMaker] to find out.
List<int> missedChances(Game game, GameReport report, Side side) {
  final repeating = _repeating(game);
  final isUsualStart = game.start.position.fen == Chess.initial.fen;
  return [
    for (final (index, move) in report.moves.indexed)
      if (move.node.side == side && !repeating[index] && !(isUsualStart && index < _openingMoves))
        if (move.before.line.isNotEmpty && !move.isBest)
          if (_isChance(move.before.score, move.after.score, side)) index,
  ];
}

/// So early, a better move is a matter of taste.
const _openingMoves = 6;

/// The longest mate that anybody has to find.
const _maxMate = 5;

/// How much the move that was played has to be worse than the best, in hundredths of a pawn.
const _minGain = 150;

/// This much is worth a puzzle even if it wins nothing that can be counted.
const _largeGain = 300;

bool _isChance(Score best, Score played, Side side) {
  if (best.pointsFor(side) < winningPoints) return false;
  if (best.pointsFor(side) - played.pointsFor(side) < _minGain) return false;
  final mate = best.mateFor(side);
  if (mate != null && mate <= _maxMate && played.mateFor(side) == null) return true;
  return best.chancesFor(side) - played.chancesFor(side) >= Judgement.mistake.minLoss;
}

/// Which moves were played while the same positions came back. Nobody was trying to win then.
List<bool> _repeating(Game game) {
  final seen = <String>{};
  var isRepeating = false;
  final result = <bool>[];
  var before = game.start.position;
  for (final MoveNode(:position) in game.toStart().toEnd().moves) {
    isRepeating = !seen.add(_keyOf(before)) || isRepeating;
    result.add(isRepeating);
    // After a pawn move, a capture, or the loss of a right to castle, nothing can come back.
    if (position.halfmoves == 0 ||
        position.castles.castlingRights != before.castles.castlingRights) {
      seen.clear();
      isRepeating = false;
    }
    before = position;
  }
  return result;
}

/// What has to be the same for a position to be the same.
String _keyOf(Position position) => position.fen.split(' ').take(4).join(' ');

/// Makes puzzles from the chances that were missed in a game.
class PuzzleMaker {
  PuzzleMaker(this._ask, {this.depth = puzzleDepth});

  final AskEngine _ask;
  final int depth;

  /// The longest line that starts with an advantage and not with a mate. A mate is never longer either.
  static const _maxMoves = 2 * _maxMate - 1;

  /// Before a mate is given, another move that only wins may not win more than this.
  static const _maxPointsBesideMate = 250;

  /// The puzzle that begins after [ply] moves of [game], if there is one.
  Future<MissedPuzzle?> make(Game game, GameReport report, int ply) async {
    final missed = report.moves[ply];
    final played = missed.node.move;
    final side = missed.node.side;
    final position = missed.positionBefore;
    final search = _Line(game.start.position, [
      for (final move in report.moves.take(ply)) move.node,
    ]);

    final choice = SolverChoice(await _askAt(search, linesToCompare), side);
    if (choice.move == played || !choice.isUnique) return null;
    // The engine may think of the move that was played now too.
    final playedScore =
        choice.lines.where((line) => line.moves.first == played).firstOrNull?.score ??
        missed.after.score;
    if (!_isChance(choice.best.score, playedScore, side)) return null;
    final gain = choice.points - playedScore.pointsFor(side);
    final mate = choice.mate;
    if (mate != null && mate > _maxMate) return null;
    if (mate == null &&
        gain < _largeGain &&
        materialWon(position, choice.best.moves.take(6), side) < 1) {
      return null;
    }

    final solution = _Solution(search, side)..add(choice, played: played);
    final isPuzzle = mate == null
        ? await _followAdvantage(solution)
        : await _followMate(solution) && await _isOnlyWayToMate(solution);
    if (!isPuzzle) return null;

    final line = solution.moves;
    final themes = themesOf(
      position,
      line,
      mate: mate,
      previous: ply == 0 ? null : report.moves[ply - 1],
    );
    return (
      ply: ply,
      start: position,
      line: line,
      alternatives: solution.alternatives,
      isOnlyMove: solution.isOnlyMove,
      themes: themes,
      difficulty: difficultyOf(position, line, themes),
      quality:
          100 *
          _confidence(position, line, gain: gain, isMate: mate != null) *
          _interest(game, line.first, ply == 0 ? null : report.moves[ply - 1].node.move),
      played: played,
    );
  }

  Future<List<EngineLine>> _askAt(_Line line, int lines) =>
      _ask(line.start, line.moves, lines: lines, depth: depth);

  /// Plays on until the mate. Returns false if the solver could reach it in more than one way.
  Future<bool> _followMate(_Solution solution) async {
    while (true) {
      if (solution.line.position.isCheckmate) return true;
      if (solution.moves.length >= _maxMoves || solution.line.isDrawn) return false;
      final lines = await _askAt(solution.line, solution.isSolversTurn ? linesToCompare : 1);
      final choice = SolverChoice(lines, solution.side);
      if (choice.mate == null || solution.isSolversTurn && !choice.isUnique) return false;
      solution.add(choice);
    }
  }

  /// Plays on for as long as there is one clear answer. Returns false if the advantage was none after
  /// all.
  Future<bool> _followAdvantage(_Solution solution) async {
    while (true) {
      if (solution.line.position.isCheckmate) break;
      if (solution.line.isDrawn || solution.line.isRepeated) return false;
      if (solution.moves.length >= _maxMoves) break;
      final lines = await _askAt(solution.line, solution.isSolversTurn ? linesToCompare : 1);
      final choice = SolverChoice(lines, solution.side);
      if (choice.points < winningPoints) return false;
      if (solution.isSolversTurn && !choice.isUnique) break;
      solution.add(choice);
    }
    solution.trim();
    return true;
  }

  /// Looks at the position before the mate once more, and further, because nothing is as annoying as a
  /// good move that counts as wrong.
  Future<bool> _isOnlyWayToMate(_Solution solution) async {
    final before = solution.line.beforeLast;
    final last = solution.moves.last;
    final lines = await _ask(before.start, before.moves, lines: 5, depth: math.max(depth, 20));
    return lines.every(
      (line) =>
          line.moves.first == last ||
          line.score.mateFor(solution.side) != null ||
          line.score.pointsFor(solution.side) <= _maxPointsBesideMate,
    );
  }

  /// How sure it is that there was something to find, from 0 to 1.
  double _confidence(
    Position position,
    List<Move> line, {
    required int gain,
    required bool isMate,
  }) {
    final next = position.play(line.first);
    final won = materialWon(position, line, position.turn);
    return math.min(
      0.99,
      0.45 +
          math.min(0.30, gain / 1000) +
          (isCapture(position, line.first) ? 0.10 : 0) +
          (next.isCheck ? 0.10 : 0) +
          (won >= 3 ? 0.10 : 0) +
          (isMate ? 0.15 : 0),
    );
  }

  /// To take what has just moved is no great discovery, and what happened in a hurry or for fun says less.
  double _interest(Game game, Move first, Move? previous) {
    final takesBack = previous != null && first.to == previous.to;
    final isBullet = GameSpeed.of(game.tags['TimeControl']) == GameSpeed.bullet;
    final isCasual = game.tags['Event']?.toLowerCase().contains('casual') ?? false;
    return (takesBack ? 0.5 : 1) * (isBullet || isCasual ? 0.75 : 1);
  }
}

/// The moves from the start of the game to a position of a puzzle.
class _Line {
  _Line(this.start, List<MoveNode> nodes)
    : moves = [for (final node in nodes) node.move],
      _positions = [start, for (final node in nodes) node.position];

  _Line._(this.start, this.moves, this._positions);

  final Position start;
  final List<Move> moves;
  final List<Position> _positions;

  Position get position => _positions.last;

  bool get isDrawn => GameStatus.of(_positions) is GameOver;

  /// Whether the position was there before.
  bool get isRepeated {
    final key = _keyOf(position);
    return _positions.reversed
        .skip(1)
        // Nothing before the last capture or pawn move can come back.
        .take(position.halfmoves)
        .any((it) => _keyOf(it) == key);
  }

  _Line get beforeLast => _Line._(
    start,
    moves.sublist(0, moves.length - 1),
    _positions.sublist(0, _positions.length - 1),
  );

  _Line followedBy(Move move) {
    final next = position.play(move);
    return _Line._(start, [...moves, move], [..._positions, next]);
  }
}

/// What the solver has to play, and what the other side answers.
class _Solution {
  _Solution(this.line, this.side);

  _Line line;
  final Side side;

  final moves = <Move>[];

  /// For each move of the solver.
  final alternatives = <List<Move>>[];
  final _areOnlyMoves = <bool>[];

  /// Whether there was a choice at each move of the solver.
  final _wereChoices = <bool>[];

  bool get isOnlyMove => !_areOnlyMoves.contains(false);
  bool get isSolversTurn => line.position.turn == side;

  void add(SolverChoice choice, {Move? played}) {
    if (isSolversTurn) {
      alternatives.add(choice.alternatives(played: played));
      _areOnlyMoves.add(choice.isOnlyMove);
      _wereChoices.add(choice.lines.length > 1);
    }
    moves.add(choice.move);
    line = line.followedBy(choice.move);
  }

  /// Ends with a move of the solver, and with one that they had to find: not the only legal one.
  void trim() {
    if (moves.length.isEven) moves.removeLast();
    while (moves.length > 1 && !_wereChoices.last) {
      moves.length -= 2;
      alternatives.removeLast();
      _areOnlyMoves.removeLast();
      _wereChoices.removeLast();
    }
  }
}
