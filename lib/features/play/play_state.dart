import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/features/play/bot_manners.dart';
import 'package:rooklab/features/play/coach.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/storage/saved_text.dart';

/// Where the game against the computer is kept while the app is closed.
///
/// Overridden in `loadApp`, because it has to be read before the first frame.
final savedPlayProvider = Provider<SavedText>(
  (ref) => throw StateError('savedPlayProvider has no value until loadApp() overrides it.'),
);

/// The time that is left.
typedef Times = ({Duration white, Duration black});

extension TimeOfSide on Times {
  Duration of(Side side) => side == Side.white ? white : black;

  Times withSide(Side side, Duration time) =>
      side == Side.white ? (white: time, black: black) : (white: white, black: time);
}

/// What ended a game.
enum EndReason {
  /// Mate, or one of the draws that need nobody to claim them.
  board,
  resignation,
  time,

  /// The user claimed a draw that the rules allow.
  claim,

  /// One side offered a draw, and the other took it.
  agreement,
}

/// The [winner] is null for a draw.
typedef GameEnd = ({EndReason reason, Side? winner});

enum HintStep {
  /// The engine is still looking.
  waiting,

  /// Which piece to look at.
  piece,

  /// The move itself.
  move,
}

/// A game against the computer.
final class PlayState {
  PlayState({
    required this.setup,
    required this.game,
    required this.times,
    this.end,
    this.review,
    this.hintStep,
    this.hint,
    this.hasFailed = false,
    this.coach = const Coach(),
    this.premove,
    this.draw,
  });

  final GameSetup setup;

  /// Opened at the position that the user looks at, which is not always the last one.
  final Game game;

  /// What was left before the first move, and after each move. Empty in a game without a clock.
  final List<Times> times;

  /// Null while the game goes on.
  final GameEnd? end;

  /// What the engine thinks of the user's last move, if it was asked.
  final ReviewedMove? review;

  /// How much of a hint the user has asked for in this position.
  final HintStep? hintStep;
  final Move? hint;

  /// Whether the opponent, or the engine that helps, has stopped working.
  final bool hasFailed;

  final Coach coach;

  /// What the user wants to play as soon as the opponent has moved. One that is not legal then stays here
  /// until the user has found another.
  final Move? premove;

  /// What was said about a draw since the last move.
  final DrawTalk? draw;

  /// The game, opened at its last position.
  late final Game line = game.toEnd();

  /// Who has to move, or had to when the game ended.
  Player get mover => setup.playerOf(line.position.turn);

  bool get isUsersTurn => end == null && mover is Person;

  /// Whether the opponent is thinking, and the user can do that too.
  bool get canPremove =>
      end == null && !hasFailed && !isPaused && mover is Opponent && setup.opponent != null;

  /// Whether the opponent has moved, and left no way to play the [premove].
  bool get isPremoveIllegal => isUsersTurn && premove != null && !line.position.isLegal(premove!);

  /// The [premove], if it still can be the next move of the user.
  Move? get plannedMove => isPremoveIllegal ? null : premove;

  /// Whether the user looks at an earlier position in which they had to move, and can do that again. During a
  /// pause they first have to decide about their last move.
  bool get canPlayOn =>
      end == null &&
      !game.isAtEnd &&
      !isPaused &&
      setup.hasHelp &&
      setup.opponent != null &&
      setup.playerOf(game.position.turn) is Person;

  /// Whether the user has made a move that can be taken back.
  bool get canTakeBack =>
      end == null && setup.hasHelp && line.moves.any((move) => setup.playerOf(move.side) is Person);

  /// Whether the game waits until the user has decided what to do about their last move.
  bool get isPaused => coach.pause != null;

  /// What the user sees of a pause. Null if there is none, or if they look at another position.
  PauseStep? get pauseStep => switch (coach.pause) {
    null => null,
    _ when game.isAtEnd => PauseStep.answer,
    PauseStep.best when game.moves.length == line.moves.length - 1 => PauseStep.best,
    _ => null,
  };

  PlayState copyWith({
    Game? game,
    List<Times>? times,
    GameEnd? end,
    bool? hasFailed,
    Coach? coach,
  }) => PlayState(
    setup: setup,
    game: game ?? this.game,
    times: times ?? this.times,
    end: end ?? this.end,
    review: review,
    hintStep: hintStep,
    hint: hint,
    hasFailed: hasFailed ?? this.hasFailed,
    coach: coach ?? this.coach,
    premove: premove,
    draw: draw,
  );

  PlayState withReview(ReviewedMove? review) => PlayState(
    setup: setup,
    game: game,
    times: times,
    end: end,
    review: review,
    hintStep: hintStep,
    hint: hint,
    hasFailed: hasFailed,
    coach: coach,
    premove: premove,
    draw: draw,
  );

  PlayState withHint(HintStep? step, [Move? hint]) => PlayState(
    setup: setup,
    game: game,
    times: times,
    end: end,
    review: review,
    hintStep: step,
    hint: hint,
    hasFailed: hasFailed,
    coach: coach,
    premove: premove,
    draw: draw,
  );

  PlayState withPremove(Move? premove) => PlayState(
    setup: setup,
    game: game,
    times: times,
    end: end,
    review: review,
    hintStep: hintStep,
    hint: hint,
    hasFailed: hasFailed,
    coach: coach,
    premove: premove,
    draw: draw,
  );

  PlayState withDraw(DrawTalk? draw) => PlayState(
    setup: setup,
    game: game,
    times: times,
    end: end,
    review: review,
    hintStep: hintStep,
    hint: hint,
    hasFailed: hasFailed,
    coach: coach,
    premove: premove,
    draw: draw,
  );
}

/// The text that keeps a game. What the engine said about it is not kept.
String writePlay(PlayState? state) => jsonEncode({
  'version': 1,
  if (state != null) ...{
    // The app starts no games between two people or two opponents yet.
    'opponent': switch (state.setup.opponent!) {
      MaiaOpponent(:final rating) => {'maia': rating},
      CharacterOpponent(:final character, :final rating) => {
        'character': character.name,
        'rating': rating,
      },
      ClassicOpponent(:final classic, :final level) => {'classic': classic.name, 'level': level},
      StockfishOpponent(:final level) => {'stockfish': level},
    },
    'side': state.setup.side!.name,
    if (!state.setup.hasHelp) 'withoutHelp': true,
    if (state.setup.timeControl case TimeControl(:final minutes, :final increment))
      'time': [minutes, increment],
    if (state.game.start.position case final start when start != Chess.initial) 'start': start.fen,
    'moves': [for (final node in state.line.moves) node.move.uci],
    'tags': state.game.tags,
    'left': [
      for (final (:white, :black) in state.times) [white.inMilliseconds, black.inMilliseconds],
    ],
    if (state.end case (:final reason, :final winner)?)
      'end': {'reason': reason.name, 'winner': winner?.name},
  },
});

/// Understands what [writePlay] writes. Throws an [Exception] for anything else.
PlayState? readPlay(String text) {
  final json = jsonDecode(text);
  if (json case {'version': 1, 'moves': final List<Object?> moves}) {
    final opponent =
        _opponentFrom(json['opponent']) ?? (throw FormatException('Not a saved opponent', text));
    var game = Game.from(
      GameNode(
        position: switch (json['start']) {
          final String fen => Chess.fromSetup(Setup.parseFen(fen), ignoreImpossibleCheck: true),
          _ => Chess.initial,
        },
      ),
      tags: {
        if (json['tags'] case final Map<String, Object?> tags)
          for (final MapEntry(:key, :value) in tags.entries) key: '$value',
      },
    );
    for (final uci in moves) {
      final move = Move.parse('$uci');
      if (move == null) throw FormatException('Not a move', uci);
      game = game.play(move);
    }
    final state = PlayState(
      setup: GameSetup(
        opponent: opponent,
        side: _side(json['side']) ?? Side.white,
        timeControl: switch (json['time']) {
          [final int minutes, final int increment] => TimeControl(minutes, increment),
          _ => null,
        },
        hasHelp: json['withoutHelp'] != true,
      ),
      game: game,
      times: [
        if (json['left'] case final List<Object?> times)
          for (final time in times)
            if (time case [final int white, final int black])
              (white: Duration(milliseconds: white), black: Duration(milliseconds: black)),
      ],
      end: switch (json['end']) {
        {'reason': final String reason, 'winner': final winner} => (
          reason: EndReason.values.byName(reason),
          winner: _side(winner),
        ),
        _ => null,
      },
    );
    final hasClock = state.setup.timeControl != null;
    if (state.times.length != (hasClock ? moves.length + 1 : 0)) {
      throw FormatException('The clock does not fit the moves', text);
    }
    return state;
  }
  if (json case {'version': 1}) return null;
  throw FormatException('Not a saved game', text);
}

Side? _side(Object? name) => Side.values.where((side) => side.name == name).firstOrNull;

Opponent? _opponentFrom(Object? json) => switch (json) {
  {'maia': final int rating} => MaiaOpponent(rating),
  {'character': final String name, 'rating': final int rating} => switch (Character.values
      .asNameMap()[name]) {
    final character? => CharacterOpponent(character, rating),
    null => null,
  },
  {'classic': final String name, 'level': final int level} => switch (Classic.values
      .asNameMap()[name]) {
    final classic? when level >= 1 && level <= classic.levels => ClassicOpponent(classic, level),
    _ => null,
  },
  {'stockfish': final int level} when level >= 1 && level <= StockfishOpponent.levels =>
    StockfishOpponent(level),
  _ => null,
};
