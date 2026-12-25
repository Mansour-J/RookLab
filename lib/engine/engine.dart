import 'dart:async';
import 'dart:math' as math;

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

  int? _lines;
  bool _isGone = false;

  /// Thinks about [task], and reports every time it has looked further ahead.
  ///
  /// The stream ends when the engine is finished, and with an [EngineException] if it breaks down. The
  /// engine stops when nobody listens any more, or when there is another task.
  Stream<Evaluation> analyse(EngineTask task) {
    final search = _Search(task);
    search.results.onCancel = () => _drop(search);
    if (_isGone) {
      search.fail();
    } else {
      _next?.finish();
      _next = search;
      _current == null ? _startNext() : _stopCurrent();
    }
    return search.results.stream;
  }

  Future<void> close() {
    _isGone = true;
    _current?.finish();
    _next?.finish();
    _current = _next = null;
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
    final search = _current = _next;
    _next = null;
    if (search == null) return;
    final EngineTask(:command, :lines, :depth) = search.task;
    if (_lines != lines) _connection.send('setoption name MultiPV value ${_lines = lines}');
    _connection
      ..send(command)
      ..send(depth == null ? 'go infinite' : 'go depth $depth');
  }

  void _stopCurrent() {
    if (_current case final current? when !current.isStopped) {
      current.isStopped = true;
      _connection.send('stop');
    }
  }

  void _drop(_Search search) {
    if (identical(search, _next)) _next = null;
    if (identical(search, _current)) _stopCurrent();
  }

  void _onLine(String line) {
    if (_expected case (:final text, :final completer) when line.trim() == text) {
      _expected = null;
      completer.complete();
    } else if (line.startsWith('bestmove')) {
      _current?.finish();
      _startNext();
    } else if (_current case final current? when !current.isStopped) {
      current.read(line);
    }
  }

  void _onGone() {
    if (_isGone) return;
    _isGone = true;
    _expected?.completer.completeError(const EngineException('It ended while starting'));
    _expected = null;
    _current?.fail();
    _next?.fail();
    _current = _next = null;
  }
}

class _Search {
  _Search(this.task);

  final EngineTask task;
  final results = StreamController<Evaluation>();
  bool isStopped = false;

  /// The lines of the depth that the engine is at, the best first.
  final _lines = <EngineLine>[];

  /// The engine has no more lines than there are moves.
  late final _expected = math.min(
    task.lines,
    task.position.legalMoves.values.fold(0, (count, squares) => count + squares.size),
  );

  void read(String text) {
    final info = readInfo(text, task.position.turn);
    if (info == null) return;
    if (info.rank == 1) _lines.clear();
    // Otherwise the lines before this one were only bounds, and have been left out.
    if (info.rank != _lines.length + 1) return;
    _lines.add(info.line);
    if (_lines.length == _expected) {
      results.add(Evaluation(depth: info.depth, lines: List.unmodifiable(_lines)));
    }
  }

  void finish() => unawaited(results.close());

  void fail() {
    results.addError(const EngineException('It ended unexpectedly'));
    finish();
  }
}
