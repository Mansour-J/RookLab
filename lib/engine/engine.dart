import 'dart:async';

import 'package:dartchess/dartchess.dart' show Move;
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/engine/uci.dart';

/// The engine ended although nobody asked it to, or never answered.
class EngineException implements Exception {
  const EngineException(this.message);

  final String message;

  @override
  String toString() => 'EngineException: $message';
}

/// A chess engine that thinks about one position at a time.
class Engine {
  Engine._(this._connection) {
    _connection.lines.listen(_onLine, onError: (_) => _onGone(), onDone: _onGone);
  }

  /// Starts an engine that uses this many [threads], and [memory] in megabytes to remember positions.
  static Future<Engine> start(
    Future<EngineConnection> Function() connect, {
    required int threads,
    required int memory,
  }) async {
    final engine = Engine._(await connect());
    try {
      engine._connection.send('uci');
      await engine._answered('uciok');
      engine._connection
        ..send('setoption name Threads value $threads')
        ..send('setoption name Hash value $memory')
        // Castling is then written as dartchess writes it: the king takes the rook.
        ..send('setoption name UCI_Chess960 value true')
        ..send('isready');
      await engine._answered('readyok');
      return engine;
    } on Object {
      await engine.close();
      rethrow;
    }
  }

  static const _patience = Duration(seconds: 20);

  final EngineConnection _connection;

  /// Waits for an answer while the engine starts.
  ({String text, Completer<void> completer})? _expected;

  /// What the engine is thinking about, until it says that it has stopped.
  _Search? _current;

  /// What it will think about after that.
  _Search? _next;

  /// What it thinks about when there is nothing else to do, the newest last. One of them is [_current] while it
  /// does.
  final _background = <_Search>[];

  int? _lines;
  int _skill = EngineTask.fullSkill;
  bool _isGone = false;

  /// Thinks about [task], and reports every time it has looked further ahead.
  ///
  /// The stream ends when the engine is finished, and with an [EngineException] if it breaks down. The
  /// engine stops when nobody listens any more, or when there is another task.
  ///
  /// A task [inBackground] waits until there is nothing else to do. If something comes in between, it
  /// starts again after that. The newest of them comes first: somebody waits for it, while games are analysed
  /// for as long as it takes.
  Stream<Evaluation> analyse(EngineTask task, {bool inBackground = false}) =>
      _begin(_Search(task), inBackground: inBackground);

  /// Thinks about [task], and returns what it says in the end. Null and errors are as with [choose].
  Future<Evaluation?> evaluate(EngineTask task) async {
    final search = _Search(task);
    Evaluation? last;
    await for (final evaluation in _begin(search)) {
      last = evaluation;
    }
    return search.choice == null ? null : last;
  }

  /// Thinks about [task], and returns the move that the engine would play. With less than its full skill,
  /// that is not always the best it has found.
  ///
  /// Returns null if there was another task before it was finished. Throws an [EngineException] if the
  /// engine breaks down.
  Future<Move?> choose(EngineTask task) async {
    final search = _Search(task);
    await _begin(search).drain<void>();
    return search.choice;
  }

  Stream<Evaluation> _begin(_Search search, {bool inBackground = false}) {
    search.results.onCancel = () => _drop(search);
    if (_isGone) {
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
    for (final search in {?_current, ?_next, ..._background}) {
      search.finish();
    }
    _current = _next = null;
    _background.clear();
    return _connection.close();
  }

  Future<void> _answered(String text) {
    if (_isGone) throw const EngineException('It ended while starting');
    final completer = Completer<void>();
    _expected = (text: text, completer: completer);
    return completer.future.timeout(
      _patience,
      onTimeout: () => throw EngineException('No $text in $_patience'),
    );
  }

  void _startNext() {
    final search = _current = _next ?? _background.lastOrNull;
    _next = null;
    if (search == null) return;
    final EngineTask(:command, :lines, :depth, :time, :skill) = search.task;
    if (_lines != lines) _connection.send('setoption name MultiPV value ${_lines = lines}');
    if (_skill != skill) _connection.send('setoption name Skill Level value ${_skill = skill}');
    _connection
      ..send(command)
      ..send(
        [
          'go',
          if (depth == null && time == null) 'infinite',
          if (depth != null) 'depth $depth',
          if (time != null) 'movetime ${time.inMilliseconds}',
        ].join(' '),
      );
  }

  void _stopCurrent() {
    if (_current case final current? when !current.isStopped) {
      current.isStopped = true;
      _connection.send('stop');
    }
  }

  void _drop(_Search search) {
    if (identical(search, _next)) _next = null;
    _background.remove(search);
    if (identical(search, _current)) _stopCurrent();
  }

  void _onLine(String line) {
    if (_expected case (:final text, :final completer) when line.trim() == text) {
      _expected = null;
      completer.complete();
    } else if (line.startsWith('bestmove')) {
      if (_current case final current? when !current.isStopped) {
        current.choice = Move.parse(line.split(' ').elementAtOrNull(1) ?? '');
      }
      _endCurrent();
      _startNext();
    } else if (_current case final current? when !current.isStopped) {
      current.read(line);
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
    search.finish();
  }

  void _onGone() {
    if (_isGone) return;
    _isGone = true;
    _expected?.completer.completeError(const EngineException('It ended while starting'));
    _expected = null;
    for (final search in {?_current, ?_next, ..._background}) {
      search.fail();
    }
    _current = _next = null;
    _background.clear();
  }
}

class _Search {
  _Search(this.task);

  final EngineTask task;
  final results = StreamController<Evaluation>();
  bool isStopped = false;

  /// What the engine would play, once it has finished.
  Move? choice;

  /// The lines of the depth that the engine is at, the best first.
  final _lines = <EngineLine>[];

  void read(String text) {
    final info = readInfo(text, task.position.turn);
    if (info == null) return;
    if (info.rank == 1) _lines.clear();
    // Otherwise the lines before this one were only bounds, and have been left out.
    if (info.rank != _lines.length + 1) return;
    _lines.add(info.line);
    if (_lines.length == task.expectedLines) {
      results.add(Evaluation(depth: info.depth, lines: List.unmodifiable(_lines)));
    }
  }

  void reset() {
    isStopped = false;
    _lines.clear();
  }

  void finish() => unawaited(results.close());

  void fail() {
    results.addError(const EngineException('It ended unexpectedly'));
    finish();
  }
}
