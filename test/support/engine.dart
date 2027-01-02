import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/engine/piece_count.dart';
import 'package:rooklab/maia/maia.dart';

/// The device for an engine, which goes by the platform that a test has chosen. It is the same on every
/// computer that runs the tests.
EngineDevice get testDevice => EngineDevice(
  name: 'this computer',
  processors: 8,
  isPhone: const {TargetPlatform.android, TargetPlatform.iOS}.contains(defaultTargetPlatform),
  isUnrestricted: const {
    TargetPlatform.windows,
    TargetPlatform.linux,
  }.contains(defaultTargetPlatform),
);

/// What Stockfish 19 says about itself, as far as it matters.
const stockfishOptions = [
  'Threads type spin default 1 min 1 max 1024',
  'Hash type spin default 16 min 1 max 33554432',
  'Clear Hash type button',
  'Ponder type check default false',
  'MultiPV type spin default 1 min 1 max 256',
  'Skill Level type spin default 20 min 0 max 20',
  'UCI_Chess960 type check default false',
  'SyzygyPath type string default <empty>',
  'SyzygyProbeLimit type spin default 7 min 0 max 7',
];

/// An engine that says what a test tells it to say. It does answer the questions that every engine has
/// to answer at once.
class FakeEngine implements EngineConnection {
  FakeEngine({
    this.name = 'Stockfish 19',
    this.options = stockfishOptions,
    this.listsOptions = true,
  });

  /// What it says about itself.
  final String? name;

  /// What can be set, and whether it says so when it is asked. The Stockfish on phones only does the first time
  /// that the app starts it.
  final List<String> options;
  final bool listsOptions;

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
    if (command == 'uci') {
      if (name != null) say('id name $name');
      if (listsOptions) options.forEach(_sayOption);
      say('uciok');
    }
    if (_setting.firstMatch(command)?[1] case final name? when !_knows(name)) {
      say('No such option: $name');
    }
    if (command == 'isready') say('readyok');
    if (_isRefused(command)) {
      say('info string CRITICAL ERROR: Unsupported position.');
      return die();
    }
    if (command.startsWith('go')) isSearching = true;
    if (command == 'stop' && isObedient) finish();
  }

  /// Stockfish 19 ends itself if it gets one of these.
  static bool _isRefused(String command) {
    if (!command.startsWith('position fen ')) return false;
    final fen = command.substring('position fen '.length).split(' moves').first;
    return Chess.fromSetup(Setup.parseFen(fen), ignoreImpossibleCheck: true).hasTooManyPieces;
  }

  static final _setting = RegExp('^setoption name (.+?) value ');

  bool _knows(String name) => options.any((option) => option.startsWith('$name type '));

  void _sayOption(String option) => say('option name $option');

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
  /// With a [code], the system has said that something was wrong.
  void die([int? code]) {
    if (code != null) _lines.addError(EngineCrash(code));
    unawaited(_lines.close());
  }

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
