import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/bots/classics.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/features/play/coach.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/maia/maia.dart';
import 'package:rooklab/maia/maia_player.dart';
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/report_storage_error.dart';

/// The game against the computer, or null if there is none.
final playProvider = NotifierProvider<PlayController, PlayState?>(PlayController.new);

/// Lives as long as the app. A game goes on where it was, but only while [isWatched]: the clock stands
/// still and nobody thinks while the user is elsewhere.
class PlayController extends Notifier<PlayState?> {
  /// An answer that comes at once does not feel like one of an opponent.
  static const _shortestAnswer = Duration(milliseconds: 600);

  /// A game that hardly began does not go to the library.
  static const minMovesToKeep = 2;

  /// How far the engine looks to give hints and feedback. It has to be done in a moment.
  static const _helpDepth = 14;
  static const _helpTime = Duration(seconds: 1);

  bool _isWatched = false;

  /// Runs while the side to move uses its time.
  Stopwatch? _used;
  Timer? _flag;

  /// Goes up whenever what somebody is thinking about is no longer needed.
  int _turn = 0;

  /// The position that the engine is looking at for the user. What it has found is kept in the [Coach].
  ({Position position, Future<AnalysedPosition?> result})? _help;

  /// Whether a hint was asked for in this game, which needs the engine.
  bool _needsEngine = false;

  // As long as these are there, the engine and Maia are kept ready.
  ProviderSubscription<Object?>? _engine;
  ProviderSubscription<Object?>? _maia;

  @override
  PlayState? build() {
    final saved = ref.watch(savedPlayProvider);
    ref.onDispose(() {
      _turn++;
      _flag?.cancel();
    });
    listenSelf((previous, next) {
      // Looking back, and hints, are not worth writing.
      final isSame =
          previous?.setup == next?.setup &&
          identical(previous?.line.position, next?.line.position) &&
          previous?.times == next?.times &&
          previous?.end == next?.end;
      if (isSame) return;
      saved.save(() => writePlay(next));
    });
    ref.listen(helpProvider, (_, _) => _keepReady());
    try {
      if (saved.initial case final text?) return readPlay(text);
    } on Object catch (error, stackTrace) {
      // Better no game than an app that does not start.
      reportStorageError(error, stackTrace, 'while reading the game against the computer');
    }
    return null;
  }

  /// What [side] has left now. Only for a game with a clock.
  Duration timeLeft(Side side) {
    final state = this.state!;
    final left = state.times.last.of(side);
    if (_used == null || state.line.position.turn != side) return left;
    final now = left - _used!.elapsed;
    return now.isNegative ? Duration.zero : now;
  }

  /// Starts a game from the position [from]. [userName] is what the user is called in it. One that is
  /// still going on ends without a result.
  void start(GameSetup setup, {required String userName, Position from = Chess.initial}) {
    _stop();
    _keepUnfinished();
    _needsEngine = false;
    final control = setup.timeControl;
    final time = control == null ? null : Duration(minutes: control.minutes);
    final now = clock.now();
    String two(int number) => '$number'.padLeft(2, '0');
    String nameOf(Player player) => switch (player) {
      Person() => userName,
      Opponent(:final name) => name,
    };
    state = PlayState(
      setup: setup,
      game: Game.from(
        GameNode(position: from),
        tags: {
          'Event': 'RookLab',
          'Date': '${now.year}.${two(now.month)}.${two(now.day)}',
          'White': nameOf(setup.white),
          'Black': nameOf(setup.black),
          'TimeControl': control == null ? '-' : '${control.minutes * 60}+${control.increment}',
        },
      ),
      times: [if (time != null) (white: time, black: time)],
    );
    final count = ref.read(countProvider);
    count(Event.areaUse(Area.play));
    if (setup.opponent case final opponent?) {
      count(
        Event.gameStart(
          opponent.counted,
          start: from == Chess.initial
              ? GameStart.ordinary
              : Chess960.numberOf(from) == null
              ? GameStart.position
              : GameStart.chess960,
          hasClock: control != null,
        ),
      );
    }
    ref.read(signalsProvider).give(Signal.gameStart);
    _goOn();
  }

  /// Puts the game away, so that another can begin. One that is still going on ends without a result.
  void close() {
    _stop();
    _keepUnfinished();
    // The screen goes with the game.
    _isWatched = false;
    state = null;
    _keepReady();
  }

  /// Tells whether the user can see the game.
  void watch({required bool isWatched}) {
    if (!ref.mounted || isWatched == _isWatched) return;
    _isWatched = isWatched;
    if (state == null) return;
    if (isWatched) ref.read(countProvider)(Event.areaUse(Area.play));
    _stop();
    isWatched ? _goOn() : _keepReady();
  }

  /// Plays a move of the user.
  void play(Move move) {
    final state = this.state;
    if (state == null || !state.isUsersTurn || !state.game.isAtEnd) return;
    _play(move);
  }

  /// Shows an earlier position, or the last one. The game itself goes on.
  void look(Game Function(Game game) at) {
    final state = this.state;
    if (state != null) this.state = state.copyWith(game: at(state.game));
  }

  /// Takes back the last move of the user, and the answer if there was one. The clocks go back too.
  void takeBack() {
    final state = this.state;
    if (state == null || !state.canTakeBack) return;
    _stop();
    var game = state.line;
    while (state.setup.playerOf(game.moves.last.side) is! Person) {
      game = game.delete();
    }
    game = game.delete();
    final times = state.times.isEmpty
        ? const <Times>[]
        : state.times.sublist(0, game.moves.length + 1);
    this.state = PlayState(
      setup: state.setup,
      game: game,
      times: times,
      coach: state.coach.before(game),
    );
    _goOn();
  }

  /// During a pause: shows what would have been better, or goes back to what was played.
  void show(PauseStep step) {
    final state = this.state;
    if (state == null || !state.isPaused) return;
    this.state = state.copyWith(
      game: step == PauseStep.best ? state.line.back() : state.line,
      coach: state.coach.withPause(step),
    );
  }

  /// Ends a pause. The move stays as it is.
  void playOn() {
    final state = this.state;
    if (state == null || !state.isPaused) return;
    this.state = state.copyWith(game: state.line, coach: state.coach.withPause(null));
    _goOn();
  }

  void resign() {
    if (state case PlayState(end: null, :final setup, :final line)) {
      final side = setup.side ?? line.position.turn;
      _finish((reason: EndReason.resignation, winner: side.opposite));
    }
  }

  /// Ends the game in a draw, if the rules give the user the right to that.
  void claimDraw() {
    if (state case final state? when state.isUsersTurn) {
      if (state.line.status case GameOngoing(:final drawClaims) when drawClaims.isNotEmpty) {
        _finish((reason: EndReason.claim, winner: null));
      }
    }
  }

  /// First says which piece to look at, and the next time what to do with it.
  Future<void> giveHint() async {
    final state = this.state;
    if (state == null || !state.isUsersTurn || !state.setup.hasHelp) return;
    if (state.hintStep == HintStep.piece) {
      this.state = state.copyWith(game: state.line).withHint(HintStep.move, state.hint);
      return;
    }
    if (state.hintStep != null) return;
    _needsEngine = true;
    _keepReady();
    this.state = state.copyWith(game: state.line).withHint(HintStep.waiting);
    final turn = _turn;
    final help = await _helpWith(state.line);
    if (!ref.mounted || turn != _turn) return;
    final move = help?.line.firstOrNull;
    this.state = move == null
        ? this.state!.withHint(null).copyWith(hasFailed: true)
        : this.state!.withHint(HintStep.piece, move);
  }

  /// Goes on after something stopped working.
  void tryAgain() {
    final state = this.state;
    if (state == null) return;
    _stop();
    this.state = state.copyWith(hasFailed: false);
    _engine?.close();
    _maia?.close();
    _engine = _maia = null;
    ref
      ..invalidate(engineProvider)
      ..invalidate(maiaProvider);
    _goOn();
  }

  void _play(Move move) {
    final state = this.state!;
    final side = state.line.position.turn;
    final increment = Duration(seconds: state.setup.timeControl?.increment ?? 0);
    final times = [
      ...state.times,
      if (state.times.isNotEmpty) state.times.last.withSide(side, timeLeft(side) + increment),
    ];
    _stopClock();
    _turn++;
    final game = state.line.play(move);
    this.state = PlayState(
      setup: state.setup,
      game: game,
      times: times,
      // What was said about the user's move stays until the next one.
      review: state.mover is Person ? null : state.review,
      coach: state.coach,
    );
    if (game.status case GameOver(:final winner)) {
      _finish((reason: EndReason.board, winner: winner));
    } else {
      _goOn();
    }
  }

  void _goOn() {
    _keepReady();
    final state = this.state;
    if (!_isWatched || state == null || state.end != null || state.hasFailed) return;
    if (state.isPaused) return;
    _startClock();
    if (state.mover case final Opponent opponent) {
      unawaited(_letOpponentPlay(opponent));
    } else if (_isCoached) {
      unawaited(_lookAhead(state.line));
    }
  }

  /// The clock stands still and the opponent does not think, until the user has decided.
  void _pause() {
    _stop();
    final state = this.state!;
    this.state = state.copyWith(game: state.line, coach: state.coach.withPause(PauseStep.answer));
    ref.read(signalsProvider).give(Signal.wrong);
  }

  void _stop() {
    _turn++;
    _help = null;
    if (state case final state? when state.hintStep == HintStep.waiting) {
      this.state = state.withHint(null);
    }
    // What was used of the time does not come back.
    if (state case final state? when _used != null && state.times.isNotEmpty) {
      final side = state.line.position.turn;
      this.state = state.copyWith(
        times: [
          ...state.times.take(state.times.length - 1),
          state.times.last.withSide(side, timeLeft(side)),
        ],
      );
    }
    _stopClock();
  }

  void _startClock() {
    final state = this.state!;
    // Nobody has to hurry before the first move.
    if (state.times.isEmpty || state.line.isAtStart) return;
    _used = clock.stopwatch()..start();
    _flag = Timer(timeLeft(state.line.position.turn), _onFlag);
  }

  void _stopClock() {
    _used = null;
    _flag?.cancel();
    _flag = null;
  }

  void _onFlag() {
    final position = state!.line.position;
    final other = position.turn.opposite;
    // Article 6.9: it is a draw if the other side could not give mate anyway.
    final winner = position.hasInsufficientMaterial(other) ? null : other;
    _finish((reason: EndReason.time, winner: winner));
  }

  void _finish(GameEnd end) {
    _stop();
    final state = this.state!;
    final game = Game.from(
      state.line.start,
      tags: {
        ...state.game.tags,
        'Result': Outcome.toPgnString(Outcome(winner: end.winner)),
        'Termination': end.reason == EndReason.time ? 'time forfeit' : 'normal',
      },
    ).toEnd();
    this.state = state
        .withHint(null)
        .copyWith(game: game, end: end, coach: state.coach.withPause(null));
    ref.read(signalsProvider).give(switch (end.winner) {
      null => Signal.gameDrawn,
      final winner when winner == state.setup.side => Signal.gameWon,
      _ => Signal.gameLost,
    });
    _keepReady();
    _count(game, switch (end.winner) {
      null => GameResult.drawn,
      final winner when winner == state.setup.side => GameResult.won,
      _ => GameResult.lost,
    });
    _keep(game, state.setup.side);
  }

  /// Only games against the computer are counted.
  void _count(Game game, GameResult result) {
    if (state!.setup.opponent case final opponent?) {
      ref.read(countProvider)(
        Event.gameFinish(opponent.counted, result: result, moves: game.moves.length),
      );
    }
  }

  void _keepUnfinished() {
    if (state case PlayState(end: null, :final line, :final setup)) {
      if (line.moves.length >= minMovesToKeep) _count(line, GameResult.unfinished);
      _keep(line, setup.side);
    }
  }

  void _keep(Game game, Side? side) {
    if (game.moves.length < minMovesToKeep) return;
    final library = ref.read(gameLibraryProvider.notifier);
    final [(:id, isNew: _)] = library.add([game.toStart()]);
    if (side != null) library.setSide(id, side);
  }

  Future<void> _letOpponentPlay(Opponent opponent) async {
    final turn = ++_turn;
    bool isNeeded() => ref.mounted && turn == _turn;
    final state = this.state!;
    final shortest = Future<void>.delayed(_shortestAnswer);
    try {
      await _reviewLastMove(isNeeded);
      if (!isNeeded()) return;
      final move = switch (opponent) {
        MaiaOpponent(:final rating) => await _askMaia(state.line, rating, chooseLikePeople),
        CharacterOpponent(:final character, :final rating) => await _askMaia(
          state.line,
          rating,
          character.choose,
        ),
        ClassicOpponent(:final classic, :final level) => await ref.read(classicsProvider)(
          classic,
          state.line.start.position,
          [for (final node in state.line.moves) node.move],
          level: level,
        ),
        final StockfishOpponent stockfish => await _askStockfish(state.line, stockfish, isNeeded),
      };
      await shortest;
      if (isNeeded() && move != null) _play(move);
    } on Object catch (error) {
      if (!isNeeded()) return;
      // Whoever does not want the download knows why nobody plays.
      if (error is! MissingDownload) {
        final isMaia = opponent.download == Download.maia;
        ref.read(countProvider)(Event.fail(isMaia ? Part.maia : Part.engine));
      }
      _stop();
      this.state = this.state!.copyWith(hasFailed: true);
    }
  }

  Future<Move> _askMaia(Game game, int rating, ChooseFromChances choose) async {
    final ask = await ref.read(maiaProvider.future);
    return ask(
      [game.start.position, for (final node in game.moves) node.position],
      rating: rating,
      choose: choose,
    );
  }

  /// Returns null if the answer is no longer needed.
  Future<Move?> _askStockfish(
    Game game,
    StockfishOpponent stockfish,
    bool Function() isNeeded,
  ) async {
    while (isNeeded()) {
      final engine = await ref.read(engineProvider.future);
      if (!isNeeded()) return null;
      final left = state!.times.isEmpty ? null : timeLeft(game.position.turn);
      final move = await engine.choose(
        _taskFor(
          game,
          depth: stockfish.depth,
          time: stockfish.thinkingTime(left),
          skill: stockfish.skill,
        ),
      );
      if (move != null) return move;
      // Something came in between. This lets a new engine take the place of the old one.
      await Future<void>.delayed(Duration.zero);
    }
    return null;
  }

  static EngineTask _taskFor(
    Game game, {
    required int? depth,
    required Duration time,
    int skill = EngineTask.fullSkill,
  }) => EngineTask(
    start: game.start.position,
    moves: game.moves.map((node) => node.move),
    position: game.position,
    lines: 1,
    depth: depth,
    time: time,
    skill: skill,
  );

  /// What the user gets to know in this game without asking for it.
  Help get _wantedHelp => switch (state) {
    PlayState(:final setup) => ref.read(helpProvider).within(setup),
    null => Help.none,
  };

  /// Whether the engine looks at every position. If only the pause needs that, it has to be there already.
  bool get _isCoached {
    final help = _wantedHelp;
    return help.needsEngine ||
        help.pausesAtBlunders && ref.read(isReadyProvider(Download.stockfish));
  }

  /// Looks at the position in which the user has to move. By the time they have, there is something to
  /// compare the move with.
  Future<void> _lookAhead(Game line) async {
    final turn = _turn;
    await _helpWith(line);
    if (!ref.mounted || turn != _turn || !_wantedHelp.judgesOpponent) return;
    // Known already, unless the computer began or the app was started again.
    await _helpWith(line.back());
  }

  /// Finds out what the last move of the user was worth, if they want to know. That can be a reason to
  /// stop the game.
  Future<void> _reviewLastMove(bool Function() isNeeded) async {
    final line = state!.line;
    if (!_isCoached || line.isAtStart) return;
    // After a pause, and after the user was elsewhere.
    if (identical(state!.review?.node.position, line.position)) return;
    if (await _helpWith(line.back()) == null || !isNeeded()) return;
    if (state!.coach.afterBestMove(line) case final coach?) {
      state = state!.copyWith(coach: coach);
    } else if (await _helpWith(line) == null || !isNeeded()) {
      return;
    }
    final review = state!.coach.review(line)!;
    state = state!.withReview(review);
    if (_wantedHelp.pausesAt(review)) _pause();
  }

  /// What the engine thinks of the last position of [game], which is the game that is on or an earlier part
  /// of it. Asked only once. Null if the engine does not work, because the game can go on without.
  Future<AnalysedPosition?> _helpWith(Game game) {
    if (state!.coach.found[game.moves.length] case final known?) return Future.value(known);
    // The nodes of a game are replaced when it goes on, but the positions in them stay the same.
    final position = game.position;
    if (_help case (position: final known, :final result) when identical(known, position)) {
      return result;
    }
    late final Future<AnalysedPosition?> result;
    // The same position can be asked about again, after the user was elsewhere.
    bool isNeeded() => ref.mounted && identical(_help?.result, result);
    Future<AnalysedPosition?> ask() async {
      try {
        final found = await _analyse(game, isNeeded);
        if (found == null || !isNeeded()) return null;
        state = state!.copyWith(coach: state!.coach.knowing(game, found));
        return found;
      } on Object {
        return null;
      }
    }

    // The first question is asked after this is set, because it looks at it.
    result = Future.microtask(ask);
    _help = (position: position, result: result);
    return result;
  }

  Future<AnalysedPosition?> _analyse(Game game, bool Function() isNeeded) async {
    while (isNeeded()) {
      final engine = await ref.read(engineProvider.future);
      if (!isNeeded()) return null;
      Evaluation? evaluation;
      final task = _taskFor(game, depth: _helpDepth, time: _helpTime);
      await for (final result in engine.analyse(task)) {
        evaluation = result;
      }
      if (evaluation != null) {
        return AnalysedPosition(evaluation.best.score, evaluation.best.moves);
      }
      await Future<void>.delayed(Duration.zero);
    }
    return null;
  }

  /// Lets the engine and Maia run while they are needed, and not any longer.
  void _keepReady() {
    final state = this.state;
    final isOn = _isWatched && state != null && state.end == null;
    final downloads = state?.setup.downloads ?? const {};
    final needsEngine = downloads.contains(Download.stockfish) || _needsEngine || _isCoached;
    if (isOn && needsEngine) {
      _engine ??= ref.listen(engineProvider, (_, _) {});
    } else {
      _engine?.close();
      _engine = null;
    }
    if (isOn && downloads.contains(Download.maia)) {
      _maia ??= ref.listen(maiaProvider, (_, _) {});
    } else {
      _maia?.close();
      _maia = null;
    }
  }
}

extension on Opponent {
  CountedOpponent get counted => switch (this) {
    MaiaOpponent(:final rating) => CountedOpponent.maia(rating),
    CharacterOpponent(:final character, :final rating) => CountedOpponent.character(
      character,
      rating,
    ),
    ClassicOpponent(:final classic, :final level) => CountedOpponent.classic(classic, level),
    StockfishOpponent(:final level) => CountedOpponent.stockfish(level),
  };
}
