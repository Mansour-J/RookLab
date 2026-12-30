import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game.dart';

/// How an exercise went.
enum ExerciseOutcome {
  /// Right at once, and without help.
  found,

  /// Without a wrong move, but with a hint.
  helped,

  /// There was a wrong move, or a move was shown.
  missed;

  bool get isSolved => this == found;
}

/// A line of moves in which the user has to find those of one side. The other side answers by itself.
///
/// Puzzles, openings and traps are all of this kind. Exercises never change: every method returns
/// another.
final class Exercise {
  Exercise(
    Position start, {
    required this.line,
    required this.side,
    this.acceptsAnyMate = false,
    this.alternatives = const {},
  }) : game = Game(start),
       wrong = null,
       hasFailed = false,
       hasHelp = false,
       isHinted = false,
       _isOver = false;

  Exercise._(
    Exercise from, {
    required this.game,
    this.wrong,
    required this.hasFailed,
    bool? hasHelp,
    this.isHinted = false,
    this._isOver = false,
  }) : hasHelp = hasHelp ?? from.hasHelp,
       line = from.line,
       side = from.side,
       acceptsAnyMate = from.acceptsAnyMate,
       alternatives = from.alternatives;

  /// The moves of both sides.
  final List<Move> line;

  /// The side whose moves the user has to find.
  final Side side;

  /// Whether another mate is as good as the one in the [line].
  final bool acceptsAnyMate;

  /// Other moves that are as good as the one in the [line], by its place there, counted from 0. The line
  /// does not go on after them, so the exercise is over.
  final Map<int, Set<Move>> alternatives;

  /// What has been played so far, without the [wrong] move.
  final Game game;

  /// The game with a wrong move at the end, until it is taken back.
  final Game? wrong;

  /// Whether there was a wrong move, or a move was shown.
  final bool hasFailed;

  /// Whether there was a hint for any of the moves.
  final bool hasHelp;

  /// Whether there was a hint for the move that is to be found now.
  final bool isHinted;

  final bool _isOver;

  /// How it went so far.
  ExerciseOutcome get outcome => switch (this) {
    _ when hasFailed => ExerciseOutcome.missed,
    _ when hasHelp => ExerciseOutcome.helped,
    _ => ExerciseOutcome.found,
  };

  /// The game that is on the board.
  Game get shown => wrong ?? game;

  bool get isDone => _isOver || game.moves.length == line.length;

  /// Whether the user has to find a move now.
  bool get isUsersTurn => !isDone && wrong == null && game.position.turn == side;

  /// Whether the other side has to move now.
  bool get isAnswerDue => !isDone && wrong == null && game.position.turn != side;

  /// The next move of the line.
  Move get _next => line[game.moves.length];

  /// The next move of the line, as it is written.
  MoveNode get solution => game.play(_next).moves.last;

  /// The user tries [move].
  Exercise attempt(Move move) {
    final attempted = game.play(move);
    if (attempted.moves.last.move == solution.move) return _advance(attempted);
    final isMate = attempted.position.isCheckmate;
    if (acceptsAnyMate && isMate || _isAlternative(attempted.moves.last.move)) {
      return Exercise._(this, game: attempted, hasFailed: hasFailed, isOver: true);
    }
    return Exercise._(this, game: game, wrong: attempted, hasFailed: true, isHinted: isHinted);
  }

  bool _isAlternative(Move move) => alternatives[game.moves.length]?.contains(move) ?? false;

  /// The other side plays its move.
  Exercise answer() => _advance(game.play(_next));

  /// Goes back to before the [wrong] move.
  Exercise takeBack() => Exercise._(this, game: game, hasFailed: hasFailed, isHinted: isHinted);

  /// Tells the user which piece to look at: the one that moves in the [solution]. A wrong move is taken back.
  Exercise hint() =>
      Exercise._(this, game: game, hasFailed: hasFailed, hasHelp: true, isHinted: true);

  /// Plays the move that the user did not find.
  Exercise reveal() => Exercise._(this, game: game.play(_next), hasFailed: true);

  Exercise _advance(Game game) => Exercise._(this, game: game, hasFailed: hasFailed);
}
