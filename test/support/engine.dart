import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/maia/maia.dart';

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

  void finish([String move = 'e2e4']) {
    isSearching = false;
    say('bestmove $move');
  }

  /// As if it had crashed.
  void die() => unawaited(_lines.close());

  @override
  Future<void> close() async {
    isClosed = true;
    unawaited(_lines.close());
  }
}

/// Plays the [moves] that a test gives it, and otherwise the first that is legal.
class FakeMaia {
  final moves = <String>[];

  /// The ratings it was asked to play with.
  final ratings = <int>[];

  /// Who chose from what it expects.
  final choosers = <ChooseFromChances>[];

  /// Whether it does not work.
  bool isBroken = false;

  Future<Move> choose(
    List<Position> positions, {
    required int rating,
    ChooseFromChances choose = chooseLikePeople,
  }) async {
    if (isBroken) throw StateError('Maia is broken');
    ratings.add(rating);
    choosers.add(choose);
    return moves.isNotEmpty ? Move.parse(moves.removeAt(0))! : _firstMoveIn(positions.last);
  }
}

/// Stands for the programs of the past. Plays the [moves] that a test gives it, and otherwise the first that is
/// legal.
class FakeClassics {
  final moves = <String>[];

  /// Which of them was asked, for which level, and after how many moves.
  final asked = <(Classic, int, int)>[];

  Future<Move> choose(
    Classic classic,
    Position start,
    List<Move> moves, {
    required int level,
  }) async {
    asked.add((classic, level, moves.length));
    if (this.moves.isNotEmpty) return Move.parse(this.moves.removeAt(0))!;
    return _firstMoveIn(moves.fold(start, (position, move) => position.play(move)));
  }
}

Move _firstMoveIn(Position position) {
  final MapEntry(key: from, value: targets) = position.legalMoves.entries.firstWhere(
    (entry) => entry.value.isNotEmpty,
  );
  return NormalMove(from: from, to: targets.squares.first);
}
