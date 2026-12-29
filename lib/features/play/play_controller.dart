import 'dart:async';

import 'package:clock/clock.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/bots/classics.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/maia/maia.dart';
import 'package:rooklab/maia/maia_player.dart';
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/storage/report_storage_error.dart';

/// The game against the computer, or null if there is none.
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

  bool _isWatched = false;

  /// Runs while the side to move uses its time.
  Stopwatch? _used;
  Timer? _flag;

  /// Goes up whenever what somebody is thinking about is no longer needed.
  int _turn = 0;

  /// What the engine thinks of the position in which the user has to move, once it is known.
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
    ref.listen(playFeedbackProvider, (_, _) => _keepReady());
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

  /// Shows an earlier position, or the last one. The game itself goes on.
  void look(Game Function(Game game) at) {
    final state = this.state;
    if (state == null) return;
    final next = state.copyWith(game: at(state.game));
    // Nothing is played that cannot be seen.
    this.state = next.game.isAtEnd ? next : next.withPremove(null);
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

  /// Plays a move of the user in an earlier [position] of the game. The game loses what came after that, and
  /// the clocks go back too.
  void playOn(Position position, Move move) {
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
    final PlayState(:setup, :line, :times) = state!;
    return PlayState(
      setup: setup,
      game: line.goTo(line.moves[count]).delete(),
      times: times.isEmpty ? times : times.sublist(0, count + 1),
    );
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
    if (state == null || !state.isUsersTurn) return;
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
    if (state.plannedMove case final move? when state.isUsersTurn) {
      // It takes no time, so the clock does not run.
      unawaited(_playPremove(move));
    } else {
      _startClock();
    }
    if (state.mover case final Opponent opponent) {
      unawaited(_letOpponentPlay(opponent));
    } else if (ref.read(playFeedbackProvider)) {
      // By the time the user has moved, there is something to compare the move with.
      unawaited(_helpWith(state.line));
    }
  }

  Future<void> _playPremove(Move move) async {
    final turn = ++_turn;
    await Future<void>.delayed(_premovePause);
    if (ref.mounted && turn == _turn) _play(move);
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
    this.state = state.withHint(null).copyWith(game: game, end: end);
    ref.read(signalsProvider).give(switch (end.winner) {
      null => Signal.gameDrawn,
      final winner when winner == state.setup.side => Signal.gameWon,
      _ => Signal.gameLost,
    });
    _keepReady();
    _keep(game, state.setup.side);
  }

  void _keepUnfinished() {
    if (state case PlayState(end: null, :final line, :final setup)) _keep(line, setup.side);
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
    } on Object {
      if (!isNeeded()) return;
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

  /// Says what the engine thinks of the last move, if that is what the user wants.
  Future<void> _reviewLastMove(bool Function() isNeeded) async {
    final state = this.state!;
    final line = state.line;
    if (!ref.read(playFeedbackProvider) || line.isAtStart) return;
    final previous = line.back();
    final before = await _helpWith(previous);
    if (before == null || !isNeeded()) return;
    final after = before.line.firstOrNull == line.moves.last.move
        ? before
        : await _analyse(line, isNeeded);
    if (after == null || !isNeeded()) return;
    this.state = this.state!.withReview(
      ReviewedMove(
        line.moves.last,
        positionBefore: previous.position,
        before: before,
        after: after,
      ),
    );
  }

  /// What the engine thinks of the last position of [game]. Asked only once. Null if the engine does not
  /// work, because the game can go on without.
  Future<AnalysedPosition?> _helpWith(Game game) {
    // The nodes of a game are replaced when it goes on, but the positions in them stay the same.
    final position = game.position;
    if (_help case (position: final known, :final result) when identical(known, position)) {
      return result;
    }
    Future<AnalysedPosition?> ask() async {
      try {
        return await _analyse(game, () => ref.mounted && identical(_help?.position, position));
      } on Object {
        return null;
      }
    }

    // The first question is asked after this is set, because it looks at it.
    final result = Future.microtask(ask);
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
    final needsEngine =
        downloads.contains(Download.stockfish) || _needsEngine || ref.read(playFeedbackProvider);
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
