import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/bots/classics.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/features/play/bot_manners.dart';
import 'package:rooklab/features/play/bot_match.dart';
import 'package:rooklab/features/play/coach.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/game_switches.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/pairing.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/library/bot_records.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/maia/maia.dart';
import 'package:rooklab/maia/maia_player.dart';
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/bot_game_table.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/report_storage_error.dart';

/// The game that is being played, or null if there is none.
final playProvider = NotifierProvider<PlayController, PlayState?>(PlayController.new);

/// Lives as long as the app. A game goes on where it was, but only while [isWatched]: the clock stands
/// still and nobody thinks while the user is elsewhere.
class PlayController extends Notifier<PlayState?> {
  /// An answer that comes at once does not feel like one of an opponent.
  static const _shortestAnswer = Duration(milliseconds: 600);

  /// How long the move of the opponent is alone on the board if the user has the next one ready. Nobody
  /// could follow two moves at once.
  static const _premovePause = Duration(milliseconds: 300);

  /// A game that hardly began does not go to the library.
  static const minMovesToKeep = 2;

  /// How far the engine looks to give hints and feedback. It has to be done in a moment.
  static const _helpDepth = 14;
  static const _helpTime = Duration(seconds: 1);

  /// How long may be thought when two bots play, and nobody would notice that nothing happens any more.
  /// None needs more than a few seconds.
  static const _patience = Duration(minutes: 1);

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

  /// When the opponent resigns, and what it thinks of a draw.
  var _manners = BotManners();

  // As long as these are there, the engine and Maia are kept ready.
  ProviderSubscription<Object?>? _engine;
  ProviderSubscription<Object?>? _maia;

  @override
  PlayState? build() {
    final saved = ref.watch(savedPlayProvider);
    _manners = BotManners();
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
          previous?.end == next?.end &&
          previous?.pace == next?.pace;
      if (isSame) return;
      saved.save(() => writePlay(next));
    });
    // Nothing else would ask how a match stands that is paused.
    ref.listen(helpProvider, (_, _) => state?.pace == Pace.paused ? _goOn() : _keepReady());
    try {
      if (saved.initial case final text?) return readPlay(text);
    } on Object catch (error, stackTrace) {
      // Better no game than an app that does not start.
      reportStorageError(error, stackTrace, 'while reading the game that was being played');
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
    _manners = BotManners();
    final control = setup.timeControl;
    final time = control == null ? null : Duration(minutes: control.minutes);
    final now = clock.now();
    String two(int number) => '$number'.padLeft(2, '0');
    // A game without names is one of White against Black, wherever it is shown.
    String? nameOf(Player player) => switch (player) {
      Person(:final name) => setup.side == null ? name : userName,
      Opponent(:final name) => name,
    };
    state = PlayState(
      setup: setup,
      game: Game.from(
        GameNode(position: from),
        tags: {
          'Event': 'RookLab',
          'Date': '${now.year}.${two(now.month)}.${two(now.day)}',
          'White': ?nameOf(setup.white),
          'Black': ?nameOf(setup.black),
          'TimeControl': control == null ? '-' : '${control.minutes * 60}+${control.increment}',
        },
      ),
      times: [if (time != null) (white: time, black: time)],
    );
    _count((_) => Event.areaUse(Area.play));
    _count(
      (opponent) => Event.gameStart(
        opponent,
        start: from == Chess.initial
            ? GameStart.ordinary
            : Chess960.numberOf(from) == null
            ? GameStart.position
            : GameStart.chess960,
        hasClock: control != null,
      ),
    );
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
    if (isWatched) _count((_) => Event.areaUse(Area.play));
    _stop();
    isWatched ? _goOn() : _keepReady();
  }

  /// Plays a move of the user.
  void play(Move move) {
    final state = this.state;
    if (state == null || !state.isUsersTurn || !state.game.isAtEnd) return;
    _play(move);
  }

  /// Keeps a move of the user until the opponent has moved, instead of any other. Null forgets it.
  void premove(Move? move) {
    final state = this.state;
    if (state == null) return;
    if (state.canPremove && state.game.isAtEnd) {
      this.state = state.withPremove(move);
      return;
    }
    // The opponent may have moved just before the user let go of the piece, or changed their mind.
    if (!state.isUsersTurn) return;
    if (move != null) {
      if (state.line.position.isLegal(move)) play(move);
    } else if (state.premove != null) {
      _stop();
      _goOn();
    }
  }

  /// Shows an earlier position, or the last one. The game itself goes on, unless two bots play: their next
  /// move would lead away from there.
  void look(Game Function(Game game) at) {
    final state = this.state;
    if (state == null) return;
    final game = at(state.game);
    if (!game.isAtEnd) {
      // Nothing is played that cannot be seen.
      premove(null);
      pauseMatch();
    }
    this.state = this.state!.copyWith(game: game);
  }

  /// Lets a game between two bots stand still.
  void pauseMatch() {
    final state = this.state;
    if (state == null || !state.isBetweenBots || state.end != null) return;
    if (state.pace == Pace.paused) return;
    _stop();
    this.state = this.state!.copyWith(pace: Pace.paused);
    _goOn();
  }

  /// Lets two bots go on from where they are.
  void resumeMatch() => _letBotsPlay(Pace.running);

  /// Lets two bots play one more move.
  void stepMatch() => _letBotsPlay(Pace.step);

  void _letBotsPlay(Pace pace) {
    final state = this.state;
    if (state == null || !state.isBetweenBots || state.end != null) return;
    this.state = state.copyWith(game: state.line, pace: pace);
    if (state.hasFailed) {
      tryAgain();
    } else if (state.pace == Pace.paused) {
      _goOn();
    }
    // Otherwise one of them is thinking already.
  }

  /// Takes back the last move of the user, and the answer if there was one. The clocks go back too.
  void takeBack() {
    final state = this.state;
    if (state == null || !state.canTakeBack) return;
    _stop();
    this.state = _after(
      state.line.moves.lastIndexWhere((move) => state.setup.playerOf(move.side) is Person),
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

  /// Plays a move of the user in an earlier [position] of the game. The game loses what came after that, and
  /// the clocks go back too.
  void playFrom(Position position, Move move) {
    final state = this.state;
    // It may have ended while the user was asked, or gone on. The positions stay the same objects then.
    if (state == null || state.end != null) return;
    final count = state.line.moves.indexWhere((node) => identical(node.position, position)) + 1;
    if (count == 0 && !identical(state.line.start.position, position)) return;
    _stop();
    this.state = _after(count);
    _play(move);
  }

  /// The game as it was after its first [count] moves, of which there are more.
  PlayState _after(int count) {
    final PlayState(:setup, :line, :times, :coach) = state!;
    final game = line.goTo(line.moves[count]).delete();
    return PlayState(
      setup: setup,
      game: game,
      times: times.isEmpty ? times : times.sublist(0, count + 1),
      coach: coach.before(game),
    );
  }

  /// Gives the game up for the user. Two people have to say which [side] does.
  void resign([Side? side]) {
    if (state case PlayState(end: null, :final setup, :final line)) {
      final loser = side ?? setup.side ?? line.position.turn;
      _finish((reason: EndReason.resignation, winner: loser.opposite));
    }
  }

  /// Ends the game in a draw because both people want that.
  void agreeOnDraw() {
    if (state case PlayState(end: null, :final setup) when setup.pairing == Pairing.people) {
      _finish((reason: EndReason.agreement, winner: null));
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

  /// From which move on the user can offer a draw again. Null if they can do that now.
  int? get nextDrawOffer => _manners.nextQuestion(state!.line.position);

  /// Offers the opponent a draw. It takes that, or says why not.
  Future<void> offerDraw() async {
    final state = this.state;
    if (state == null || !state.isUsersTurn || state.setup.opponent == null) return;
    if (state.draw == DrawTalk.offered) return acceptDraw();
    if (state.draw == DrawTalk.asked || nextDrawOffer != null) return;
    this.state = state.copyWith(game: state.line).withHint(null).withDraw(DrawTalk.asked);
    _keepReady();
    final turn = _turn;
    final shortest = Future<void>.delayed(_shortestAnswer);
    final judged = await _helpWith(state.line);
    await shortest;
    if (!ref.mounted || turn != _turn) return;
    if (judged == null) {
      this.state = this.state!.withDraw(null).copyWith(hasFailed: true);
      return;
    }
    final reason = _manners.decline(state.line.position, _chancesIn(judged));
    if (reason == null) return _finish((reason: EndReason.agreement, winner: null));
    this.state = this.state!.withDraw(reason);
  }

  /// Takes the draw that the opponent offers.
  void acceptDraw() {
    if (state case PlayState(draw: DrawTalk.offered, isUsersTurn: true)) {
      _finish((reason: EndReason.agreement, winner: null));
    }
  }

  /// First says which piece to look at, and the next time what to do with it.
  Future<void> giveHint() async {
    final state = this.state;
    if (state == null || !state.isUsersTurn) return;
    // Nobody helps one of two people against the other.
    if (!state.setup.hasHelp || state.setup.side == null) return;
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
      premove: state.mover is Person ? null : state.premove,
      pace: state.pace == Pace.step ? Pace.paused : state.pace,
      coach: state.coach,
    );
    if (game.status case GameOver(:final winner)) {
      _finish((reason: EndReason.board, winner: winner));
    } else if (state.isBetweenBots ? drawBetweenBots(game) : null case final reason?) {
      _finish((reason: reason, winner: null));
    } else {
      _goOn();
    }
  }

  void _goOn() {
    _keepReady();
    final state = this.state;
    if (!_isWatched || state == null || state.end != null || state.hasFailed) return;
    if (state.isPaused) return;
    if (state.pace == Pace.paused) {
      // A bar has to show how it stands now, and not how it stood before the last move.
      if (_isCoached) unawaited(_helpWith(state.line));
      return;
    }
    if (state.plannedMove case final move? when state.isUsersTurn) {
      // It takes no time, so the clock does not run.
      unawaited(_playPremove(move));
    } else {
      _startClock();
    }
    if (state.mover case final Opponent opponent) {
      unawaited(_letOpponentPlay(opponent));
    } else if (_isCoached || _needsJudgement) {
      unawaited(_lookAhead(state.line));
    }
  }

  Future<void> _playPremove(Move move) async {
    final turn = ++_turn;
    await Future<void>.delayed(_premovePause);
    if (ref.mounted && turn == _turn) _play(move);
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
    if (state case final state? when state.premove != null) {
      this.state = state.withPremove(null);
    }
    if (state case final state? when state.hintStep == HintStep.waiting) {
      this.state = state.withHint(null);
    }
    if (state case final state? when state.draw == DrawTalk.asked) {
      this.state = state.withDraw(null);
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
        'Termination': switch (end.reason) {
          EndReason.time => 'time forfeit',
          EndReason.tooLong => 'adjudication',
          _ => 'normal',
        },
      },
    ).toEnd();
    this.state = state
        .withHint(null)
        .copyWith(game: game, end: end, coach: state.coach.withPause(null));
    ref.read(signalsProvider).give(switch (end.winner) {
      null => Signal.gameDrawn,
      // If nobody in particular is the user, whoever won may be glad.
      final winner when winner == (state.setup.side ?? winner) => Signal.gameWon,
      _ => Signal.gameLost,
    });
    _keepReady();
    _countEnd(game, switch (end.winner) {
      null => GameResult.drawn,
      final winner when winner == state.setup.side => GameResult.won,
      _ => GameResult.lost,
    });
    _keep(game, state.setup.side);
  }

  void _countEnd(Game game, GameResult result) =>
      _count((opponent) => Event.gameFinish(opponent, result: result, moves: game.moves.length));

  /// Only games against the computer are counted. STATISTICS.md promises that, so everything goes through
  /// here, also what goes wrong in a game.
  void _count(Event Function(CountedOpponent opponent) event) {
    if (state?.setup.opponent case final opponent?) {
      ref.read(countProvider)(event(opponent.counted));
    }
  }

  void _keepUnfinished() {
    if (state case PlayState(end: null, :final line, :final setup)) {
      if (line.moves.length >= minMovesToKeep) _countEnd(line, GameResult.unfinished);
      _keep(line, setup.side);
    }
  }

  void _keep(Game game, Side? side) {
    if (game.moves.length < minMovesToKeep) return;
    final library = ref.read(gameLibraryProvider.notifier);
    final [(:id, :isNew)] = library.add([game.toStart()]);
    if (side != null) library.setSide(id, side);
    // Somebody can play the same game twice in a day, and both of them count.
    _addToRecord(isNew ? id : newId());
  }

  /// Whether nobody had set up the position in which the game began.
  static bool _isOrdinary(Game game) {
    final start = game.start.position;
    return start == Chess.initial || Chess960.numberOf(start) != null;
  }

  /// Adds the game to the record against the opponent, if it has a result and is an ordinary one.
  void _addToRecord(String id) {
    final PlayState(:setup, :end, :game) = state!;
    final opponent = setup.opponent;
    if (opponent == null || end == null || !_isOrdinary(game)) return;
    ref
        .read(botRecordsProvider.notifier)
        .add(
          id,
          bot: opponent.name,
          outcome: switch (end.winner) {
            null => BotGameOutcome.drawn,
            final winner when winner == setup.side => BotGameOutcome.won,
            _ => BotGameOutcome.lost,
          },
        );
  }

  Future<void> _letOpponentPlay(Opponent opponent) async {
    final turn = ++_turn;
    bool isNeeded() => ref.mounted && turn == _turn;
    final state = this.state!;
    final shortest = Future<void>.delayed(switch (state.pace) {
      _ when !state.isBetweenBots => _shortestAnswer,
      Pace.running => ref.read(matchSpeedProvider).shortestMove,
      // Whoever asks for one move wants to see it.
      _ => Duration.zero,
    });
    Future<T> inTime<T>(Future<T> thinking) =>
        state.isBetweenBots ? thinking.timeout(_patience) : thinking;
    try {
      if (state.isBetweenBots) await _waitFor(opponent);
      if (!isNeeded()) return;
      await inTime(_reviewLastMove(isNeeded));
      if (!isNeeded()) return;
      if (await _isGivingUp()) {
        await shortest;
        if (isNeeded()) _finish((reason: EndReason.resignation, winner: state.setup.side));
        return;
      }
      final answer = switch (opponent) {
        MaiaOpponent(:final rating) => _askMaia(state.line, rating, chooseLikePeople),
        CharacterOpponent(:final character, :final rating) => _askMaia(
          state.line,
          rating,
          character.choose,
        ),
        ClassicOpponent(:final classic, :final level) => ref.read(classicsProvider)(
          classic,
          state.line.start.position,
          [for (final node in state.line.moves) node.move],
          level: level,
        ),
        final StockfishOpponent stockfish => _askStockfish(state.line, stockfish, isNeeded),
      };
      final move = await inTime(answer);
      await shortest;
      if (isNeeded() && move != null) _play(move);
    } on Object catch (error, stackTrace) {
      if (!isNeeded()) return;
      // Whoever does not want the download knows why nobody plays.
      if (error is! MissingDownload && error is! ImpossiblePosition) {
        final isMaia = opponent.download == Download.maia;
        _count((_) => Event.fail(isMaia ? Part.maia : Part.engine));
        // The engine says by itself why it has broken down.
        if (error is! EngineException) {
          FlutterError.reportError(
            FlutterErrorDetails(
              exception: error,
              stack: stackTrace,
              library: 'RookLab',
              context: ErrorDescription('while the computer was choosing a move'),
            ),
          );
        }
      }
      _stop();
      this.state = this.state!.copyWith(hasFailed: true);
    }
  }

  /// Waits until [opponent] can think, and the engine too if there is a bar. They may have to be downloaded,
  /// and that takes as long as it takes.
  Future<void> _waitFor(Opponent opponent) async {
    switch (opponent.download) {
      case Download.stockfish:
        await ref.read(engineProvider.future);
      case Download.maia:
        await ref.read(maiaProvider.future);
      case _:
    }
    if (!_isCoached) return;
    try {
      await ref.read(engineProvider.future);
    } on Object {
      // Two bots can play without a bar.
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
    // It thinks about one position at a time.
    _help = null;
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
      // Something came in between.
      await engine.whenFree();
      // This lets a new engine take the place of the old one.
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

  /// Whether it matters to the opponent what the engine thinks, which the user does not get to know. Like the
  /// pause, that is no reason to download it.
  bool get _needsJudgement =>
      state?.setup.opponent != null &&
      ref.read(isReadyProvider(Download.stockfish)) &&
      _manners.needsJudgement(
        state!.line.position,
        resigns: ref.read(botsResignProvider),
        offersDraws: ref.read(botsOfferDrawsProvider),
      );

  /// Looks at the position in which the user has to move. By the time they have, there is something to
  /// compare the move with. And the opponent may want to offer a draw.
  Future<void> _lookAhead(Game line) async {
    final turn = _turn;
    final found = await _helpWith(line);
    if (!ref.mounted || turn != _turn || found == null) return;
    _considerDraw();
    if (!_wantedHelp.judgesOpponent) return;
    // Known already, unless the computer began or the app was started again.
    await _helpWith(line.back());
  }

  /// How likely the user was to win whenever they had to move, as far as that is known. The last time comes
  /// last.
  List<double> get _chances {
    final PlayState(:setup, :line, :coach) = state!;
    final positions = [line.start.position, for (final node in line.moves) node.position];
    return [
      for (final (played, position) in positions.indexed)
        if (position.turn == setup.side)
          if (coach.found[played] case final known?) _chancesIn(known),
    ];
  }

  /// How likely the user is to win.
  double _chancesIn(AnalysedPosition position) {
    final chances = position.score.winningChances;
    return state!.setup.side == Side.white ? chances : 1 - chances;
  }

  /// Lets the opponent offer a draw, unless the user is busy with something else.
  void _considerDraw() {
    final state = this.state!;
    final isFree = state.plannedMove == null && state.hintStep == null && state.draw == null;
    if (!isFree || !ref.read(botsOfferDrawsProvider)) return;
    if (_manners.offersDraw(state.line.position, _chances)) {
      this.state = state.withDraw(DrawTalk.offered);
    }
  }

  /// Whether the opponent, who has to move, resigns instead.
  Future<bool> _isGivingUp() async {
    if (!ref.read(botsResignProvider) || !_needsJudgement) return false;
    final line = state!.line;
    final chances = _chances;
    if (!BotManners.looksLost(chances)) return false;
    // Who starts from a position that is won already wants to practise how that is done.
    if (!_isOrdinary(line) && chances.every(BotManners.isLost)) return false;
    // The last move of the user may have changed everything.
    final found = await _helpWith(line);
    return found != null && BotManners.isLost(_chancesIn(found));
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
      final evaluation = await engine.evaluate(_taskFor(game, depth: _helpDepth, time: _helpTime));
      if (evaluation != null) {
        return AnalysedPosition(evaluation.best.score, evaluation.best.moves);
      }
      await engine.whenFree();
      await Future<void>.delayed(Duration.zero);
    }
    return null;
  }

  /// Lets the engine and Maia run while they are needed, and not any longer.
  void _keepReady() {
    final state = this.state;
    final isOn = _isWatched && state != null && state.end == null;
    final downloads = state?.setup.downloads ?? const {};
    final needsEngine =
        downloads.contains(Download.stockfish) ||
        _needsEngine ||
        _isCoached ||
        _needsJudgement ||
        state?.draw == DrawTalk.asked;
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
