import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/features/play/bot_manners.dart';
import 'package:rooklab/features/play/coach.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/pairing.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/storage/saved_text.dart';

/// Where the game is kept while the app is closed.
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

  /// Somebody claimed a draw that the rules allow. For two bots that happens by itself.
  claim,

  /// One side offered a draw and the other took it, or two people wanted one.
  agreement,

  /// Two bots have played for so long that nobody has to watch any further. A draw.
  tooLong,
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

/// How a game between two bots goes on. All others are always [running].
enum Pace {
  running,

  /// One of them makes a move, and then the game is [paused].
  step,
  paused,
}

/// A game against the computer, between two people, or between two bots.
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
    this.pace = Pace.running,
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

  final Pace pace;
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

  /// Whether the user only watches.
  bool get isBetweenBots => setup.pairing == Pairing.bots;

  /// Whether it is up to somebody at this device to move.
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

  /// Whether the user, or one of two people, has made a move that can be taken back.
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
    Pace? pace,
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
    pace: pace ?? this.pace,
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
    pace: pace,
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
    pace: pace,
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
    pace: pace,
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
    pace: pace,
    coach: coach,
    premove: premove,
    draw: draw,
  );
}

/// The text that keeps a game. What the engine said about it is not kept.
String writePlay(PlayState? state) => jsonEncode({
  'version': 2,
  if (state != null) ...{
    'white': _write(state.setup.white),
    'black': _write(state.setup.black),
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
    if (state.pace != Pace.running) 'paused': true,
  },
});

Map<String, Object?> _write(Player player) => switch (player) {
  Person(:final name) => {'person': name},
  MaiaOpponent(:final rating) => {'maia': rating},
  CharacterOpponent(:final character, :final rating) => {
    'character': character.name,
    'rating': rating,
  },
  ClassicOpponent(:final classic, :final level) => {'classic': classic.name, 'level': level},
  StockfishOpponent(:final level) => {'stockfish': level},
};

/// Understands what [writePlay] writes, and what it wrote in earlier versions of the app. Throws an
/// [Exception] for anything else.
PlayState? readPlay(String text) {
  final json = _inVersion2(jsonDecode(text));
  if (json case {'version': 2, 'moves': final List<Object?> moves}) {
    final (white, black) = (_playerFrom(json['white']), _playerFrom(json['black']));
    if (white == null || black == null) throw FormatException('Not a saved player', text);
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
      setup: GameSetup.between(
        white: white,
        black: black,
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
      pace: json['paused'] == true ? Pace.paused : Pace.running,
    );
    final hasClock = state.setup.timeControl != null;
    if (state.times.length != (hasClock ? moves.length + 1 : 0)) {
      throw FormatException('The clock does not fit the moves', text);
    }
    return state;
  }
  if (json case {'version': 2}) return null;
  throw FormatException('Not a saved game', text);
}

/// Until version 1.9.0 of the app every game was against the computer. What was kept is the opponent, and
/// the side of the user.
Object? _inVersion2(Object? json) {
  if (json is! Map<String, Object?> || json['version'] != 1) return json;
  const user = {'person': null};
  final opponent = json['opponent'];
  final isBlack = json['side'] == 'black';
  return {
    ...json,
    'version': 2,
    'white': isBlack ? opponent : user,
    'black': isBlack ? user : opponent,
  };
}

Side? _side(Object? name) => Side.values.where((side) => side.name == name).firstOrNull;

Player? _playerFrom(Object? json) => switch (json) {
  {'person': final String? name} => Person(name),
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
