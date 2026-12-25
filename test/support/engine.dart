import 'dart:async';

import 'package:rooklab/engine/engine_connection.dart';

/// An engine that says what a test tells it to say. It does answer the questions that every engine has
/// to answer at once.
class FakeEngine implements EngineConnection {
  final commands = <String>[];
  final _lines = StreamController<String>();
  bool isClosed = false;

  /// Whether it is thinking.
  bool isSearching = false;

  /// Whether it stops when it is told to.
  bool isObedient = true;

  /// The last position that it was asked about.
  String get position => commands.lastWhere((command) => command.startsWith('position'));

  String get go => commands.lastWhere((command) => command.startsWith('go'));

  @override
  Stream<String> get lines => _lines.stream;

  @override
  void send(String command) {
    commands.add(command);
    if (command == 'uci') say('uciok');
    if (command == 'isready') say('readyok');
    if (command.startsWith('go')) isSearching = true;
    if (command == 'stop' && isObedient) finish();
  }

  void say(String line) {
    if (!_lines.isClosed) _lines.add(line);
  }

  /// Reports lines such as `cp 35 pv e2e4 e7e5`, the best first.
  void report(int depth, List<String> lines) {
    for (final (index, line) in lines.indexed) {
      say('info depth $depth seldepth 9 multipv ${index + 1} score $line');
    }
  }

  void finish() {
    isSearching = false;
    say('bestmove e2e4');
  }

  /// As if it had crashed.
  void die() => unawaited(_lines.close());

  @override
  Future<void> close() async {
    isClosed = true;
    unawaited(_lines.close());
  }
}
