import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Move;
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/engine/uci.dart';

/// The engine ended although nobody asked it to, or never answered.
class EngineException implements Exception {
  const EngineException(this.message);

  final String message;

  @override
  String toString() => 'EngineException: $message';
}

/// No engine is asked about such a position. This one still works. See [EngineTask.isImpossible].
final class ImpossiblePosition extends EngineException {
  const ImpossiblePosition() : super('A side has too many pieces');
}

/// A chess engine that thinks about one position at a time.
class Engine {
  Engine._(this._connection, {required this.isTrusted, this._onFailure}) {
    _connection.lines.listen(
      _onLine,
      onError: (Object error) =>
          _onGone(error is EngineCrash ? ', with the code ${error.code}' : ''),
      onDone: _onGone,
    );
  }

  /// Starts an engine that uses this many [threads], and [memory] in megabytes to remember positions. It
  /// finds tablebases in the folders of [tables], which are written as the engine wants them.
  ///
  /// One that is not [isTrusted] only gets what it says it knows. It may also fall silent, or answer with moves
  /// that are not legal. That is then the same as if it had broken down.
  ///
  /// Once it has started, [onFailure] hears why it has broken down, whoever has asked it something by then.
  static Future<Engine> start(
    Future<EngineConnection> Function() connect, {
    required int threads,
    required int memory,
    String? tables,
    bool isTrusted = true,
    void Function(EngineException reason)? onFailure,
  }) async {
    final engine = Engine._(await connect(), isTrusted: isTrusted, onFailure: onFailure);
    try {
      engine._connection.send('uci');
      await engine._answered('uciok', _patience);
      // Some choose a number for themselves, and say so with a zero.
      if (engine._option('Threads')?.fallback != '0') engine._set('Threads', threads);
      engine
        .._set('Hash', memory)
        // Castling is then written as dartchess writes it: the king takes the rook.
        .._set('UCI_Chess960', true);
      if (tables != null) {
        engine
          .._tables = tables
          .._set('SyzygyPath', tables);
      }
      engine._connection.send('isready');
      // Others may have a large network to load.
      await engine._answered('readyok', isTrusted ? _patience : _patience * 3);
      return engine;
    } on Object {
      await engine.close();
      rethrow;
    }
  }

  static const _patience = Duration(seconds: 20);

  /// For how long an engine may go on after it was told to stop.
  static const _patienceToStop = Duration(seconds: 5);

  final EngineConnection _connection;
  final void Function(EngineException reason)? _onFailure;

  /// Whether it is known to behave, which Stockfish is.
  final bool isTrusted;

  /// What it calls itself.
  String? name;

  /// What it says can be set, by the name in small letters.
  final _options = <String, UciOption>{};

  /// How something can be set, or null if the engine does not know it.
  ///
  /// Stockfish knows everything that the app sets, and is not asked. On phones it is a part of the app, and lists
  /// its options only the first time that it is started there.
  UciOption? _option(String name) => isTrusted ? UciOption(name) : _options[name.toLowerCase()];

  /// How many moves it can compare.
  int get mostLines => _option('MultiPV')?.fit(_manyLines) ?? 1;

  static const _manyLines = 500;

  bool get knowsChess960 => _option('UCI_Chess960') != null;

  /// The folders in which it finds tablebases, if there are any.
  String? get tables => _tables;

  /// Waits for an answer while the engine starts.
  ({String text, Completer<void> completer})? _expected;

  /// What the engine is thinking about, until it says that it has stopped.
  _Search? _current;

  /// What it will think about after that.
  _Search? _next;

  /// What it thinks about when there is nothing else to do, the newest last. One of them is [_current] while it
  /// does.
  final _background = <_Search>[];

  /// For those who wait in [whenFree].
  Completer<void>? _free;

  /// When to do something about an engine that is not trusted.
  Timer? _deadline;

  int? _lines;
  int _skill = EngineTask.fullSkill;
  String? _tables;
  bool _usesTables = true;
  bool _isGone = false;

  /// Thinks about [task], and reports every time it has looked further ahead.
  ///
  /// The stream ends when the engine is finished, and with an [EngineException] if it breaks down, or if it
  /// must not get this task. The
  /// engine stops when nobody listens any more, or when there is another task.
  ///
  /// A task [inBackground] waits until there is nothing else to do. If something comes in between, it
  /// starts again after that. The newest of them comes first: somebody waits for it, while games are analysed
  /// for as long as it takes.
  Stream<Evaluation> analyse(EngineTask task, {bool inBackground = false}) =>
      _begin(_Search(task, mostLines), inBackground: inBackground);

  /// Thinks about [task], and returns what it says in the end. Null and errors are as with [choose]. It is also null if
  /// [until] came first: then nobody wants the answer any more, and the engine stops.
  Future<Evaluation?> evaluate(EngineTask task, {Future<void>? until}) async {
    final search = _Search(task, mostLines);
    Evaluation? last;
    final end = Completer<void>();
    final listening = _begin(search).listen(
      (evaluation) => last = evaluation,
      onError: end.completeError,
      onDone: end.complete,
      cancelOnError: true,
    );
    await Future.any([end.future, ?until]);
    unawaited(listening.cancel());
    return search.choice == null ? null : last;
  }

  /// Thinks about [task], and returns the move that the engine would play. With less than its full skill,
  /// that is not always the best it has found.
  ///
  /// Returns null if there was another task before it was finished, see [whenFree]. Throws an [EngineException]
  /// if the engine breaks down.
  Future<Move?> choose(EngineTask task) async {
    final search = _Search(task, mostLines);
    await _begin(search).drain<void>();
    return search.choice;
  }

  /// Completes when it does nothing any more for which somebody waits in front, or when it is gone.
  ///
  /// Whoever has got no answer because something came in between waits for this before asking again. Two of them, such
  /// as a game and an exercise on another page, would interrupt each other for ever without it.
  Future<void> whenFree() => _isFree ? Future.value() : (_free ??= Completer()).future;

  bool get _isFree =>
      _isGone || _next == null && (_current == null || _background.contains(_current));

  void _tellIfFree() {
    if (!_isFree) return;
    _free?.complete();
    _free = null;
  }

  Stream<Evaluation> _begin(_Search search, {bool inBackground = false}) {
    search.results.onCancel = () => _drop(search);
    if (search.task.isImpossible) {
      search.fail(const ImpossiblePosition());
    } else if (_isGone) {
      search.fail();
    } else if (inBackground) {
      final isIdle = _background.contains(_current);
      _background.add(search);
      if (_current == null) {
        _startNext();
      } else if (isIdle) {
        _stopCurrent();
      }
    } else {
      _next?.finish();
      _next = search;
      _current == null ? _startNext() : _stopCurrent();
    }
    return search.results.stream;
  }

  Future<void> close() {
    _isGone = true;
    _deadline?.cancel();
    for (final search in {?_current, ?_next, ..._background}) {
      search.finish();
    }
    _current = _next = null;
    _background.clear();
    _tellIfFree();
    return _connection.close();
  }

  Future<void> _answered(String text, Duration patience) {
    if (_isGone) throw const EngineException('It ended while starting');
    final completer = Completer<void>();
    _expected = (text: text, completer: completer);
    return completer.future.timeout(
      patience,
      onTimeout: () => throw EngineException('No $text in $patience'),
    );
  }

  void _set(String name, Object value) {
    final option = _option(name);
    if (option == null) return;
    _connection.send(
      'setoption name ${option.name} value ${value is int ? option.fit(value) : value}',
    );
  }

  /// No tablebase has more pieces, and with none they are not used.
  static const _mostPieces = 7;

  void _startNext() {
    final search = _current = _next ?? _background.lastOrNull;
    _next = null;
    _tellIfFree();
    if (search == null) return;
    final task = search.task;
    final EngineTask(:lines, :limit, :skill, :usesTables) = task;
    if (_lines != lines) _set('MultiPV', _lines = lines);
    if (_skill != skill) _set('Skill Level', _skill = skill);
    if (_tables != null && _usesTables != usesTables) {
      _usesTables = usesTables;
      _set('SyzygyProbeLimit', usesTables ? _mostPieces : 0);
    }
    _connection
      ..send(knowsChess960 ? task.command : task.ordinaryCommand)
      ..send('go ${limit == EngineLimit.none ? 'infinite' : limit.write()}');
    _expectWithin(_patience, _giveUp);
  }

  void _stopCurrent() {
    if (_current case final current? when !current.isStopped) {
      current.isStopped = true;
      _connection.send('stop');
      _expectWithin(_patienceToStop, _giveUp);
    }
  }

  void _expectWithin(Duration time, void Function() otherwise) {
    _deadline?.cancel();
    if (!isTrusted) _deadline = Timer(time, otherwise);
  }

  void _giveUp([String why = '']) {
    _onGone(why);
    unawaited(_connection.close());
  }

  void _drop(_Search search) {
    if (identical(search, _next)) _next = null;
    _background.remove(search);
    identical(search, _current) ? _stopCurrent() : _tellIfFree();
  }

  void _onLine(String line) {
    if (isTrusted && line.startsWith('No such option')) {
      // Rather no engine than one that does something else than the user has chosen.
      _giveUp(', because it does not know an option');
    } else if (_expected case (:final text, :final completer)) {
      if (line.trim() == text) {
        _expected = null;
        completer.complete();
      } else if (UciOption.read(line) case final option?) {
        _options[option.name.toLowerCase()] = option;
      } else {
        name ??= readEngineName(line);
      }
    } else if (line.startsWith('bestmove')) {
      _deadline?.cancel();
      if (_current case final current? when !current.isStopped) {
        current.choice = Move.parse(line.split(' ').elementAtOrNull(1) ?? '');
      }
      _endCurrent();
      _startNext();
    } else if (_current case final current? when !current.isStopped) {
      final wasSilent = !current.hasSpoken;
      current.read(line, isTrusted: isTrusted);
      if (!wasSilent || !current.hasSpoken) return;
      // From now on it may take its time, unless it was told how long.
      _deadline?.cancel();
      if (current.task.limit.time case final time?) {
        _expectWithin(time + const Duration(seconds: 1), () {
          // Its time is over, so it does not wait in the background to start again.
          _background.remove(current);
          _stopCurrent();
        });
      }
    }
  }

  void _endCurrent() {
    final search = _current;
    if (search == null) return;
    if (_background.contains(search)) {
      // Something else came in between, so it has to start again later.
      if (search.isStopped) return search.reset();
      _background.remove(search);
    }
    final isNonsense = !isTrusted && !search.isStopped && !search.hasSpoken && !search.isForced;
    isNonsense ? search.fail() : search.finish();
  }

  /// It is gone, and [why] is how the sentence about that goes on.
  void _onGone([String why = '']) {
    if (_isGone) return;
    _isGone = true;
    _deadline?.cancel();
    final reason = EngineException('It ended unexpectedly$why');
    if (_expected case (text: _, :final completer)) {
      completer.completeError(EngineException('It ended while starting$why'));
    } else {
      _onFailure?.call(reason);
    }
    _expected = null;
    for (final search in {?_current, ?_next, ..._background}) {
      search.fail(reason);
    }
    _current = _next = null;
    _background.clear();
    _tellIfFree();
  }
}

class _Search {
  _Search(this.task, int mostLines) : _expectedLines = math.min(task.expectedLines, mostLines);

  final EngineTask task;
  final int _expectedLines;
  final results = StreamController<Evaluation>();
  bool isStopped = false;

  /// Whether the engine has said something that makes sense.
  bool hasSpoken = false;

  /// What the engine would play, once it has finished.
  Move? choice;

  /// Whether that is the only move there is. Some engines do not think before they say it.
  bool get isForced => switch (choice) {
    final move? => task.choices == 1 && task.position.isLegal(move),
    null => false,
  };

  /// The lines of the depth that the engine is at, the best first.
  final _lines = <EngineLine>[];

  void read(String text, {required bool isTrusted}) {
    final info = readInfo(text, task.position.turn);
    if (info == null) return;
    if (info.rank == 1) _lines.clear();
    // Otherwise the lines before this one were only bounds, and have been left out.
    if (info.rank != _lines.length + 1) return;
    final line = isTrusted ? info.line : _legalPartOf(info.line);
    if (line == null) return;
    _lines.add(line);
    if (_lines.length == _expectedLines) {
      hasSpoken = true;
      results.add(Evaluation(depth: info.depth, lines: List.unmodifiable(_lines)));
    }
  }

  /// Nobody looks further than this into what an engine expects.
  static const _maxMoves = 20;

  /// The first moves of [line] that can be played, written as dartchess writes them. Null if there are none.
  EngineLine? _legalPartOf(EngineLine line) {
    final moves = <Move>[];
    var position = task.position;
    for (final move in line.moves.take(_maxMoves)) {
      if (!position.isLegal(move)) break;
      moves.add(position.normalizeMove(move));
      position = position.playUnchecked(move);
    }
    return moves.isEmpty ? null : EngineLine(score: line.score, moves: moves);
  }

  void reset() {
    isStopped = false;
    hasSpoken = false;
    _lines.clear();
  }

  void finish() => unawaited(results.close());

  void fail([EngineException reason = const EngineException('It ended unexpectedly')]) {
    results.addError(reason);
    finish();
  }
}
