// Counts what would happen if the bots resigned and offered draws in games that they played to the end:
//
//     dart --packages=.dart_tool/package_config.json tool/bot_match.dart maia:1100 maia:1300 20 to-the-end
//     dart --packages=.dart_tool/package_config.json tool/bot_manners.dart path/to/stockfish build/bot_match.pgn
//
// Stockfish thinks as long as it does in the app. What it says goes to build/bot_manners.json, to try other
// numbers than those in lib/features/play/bot_manners.dart.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/engine/uci.dart';
import 'package:rooklab/features/play/bot_manners.dart';

/// How many games are judged at the same time.
final _workers = max(1, Platform.numberOfProcessors ~/ 4);

/// How likely White is to win in each position.
typedef _Game = ({List<Position> positions, List<double> chances, String result, String name});

Future<void> main(List<String> arguments) async {
  final [stockfish, ...files] = arguments;
  final waiting = [
    for (final file in files) ...PgnGame.parseMultiGamePgn(File(file).readAsStringSync()),
  ];
  final games = <_Game>[];
  Future<void> work() async {
    final engine = await _Judge.start(stockfish);
    while (waiting.isNotEmpty) {
      games.add(await engine.judge(waiting.removeLast()));
    }
    engine.stop();
  }

  await Future.wait([for (var worker = 0; worker < _workers; worker++) work()]);
  File('build/bot_manners.json').writeAsStringSync(
    jsonEncode([
      for (final (:positions, :chances, :result, :name) in games)
        {
          'name': name,
          'result': result,
          'first': positions.first.fullmoves,
          'chances': [for (final chance in chances) double.parse(chance.toStringAsFixed(4))],
        },
    ]),
  );

  // Each game counts twice: once for each side that could be the user.
  final resigned = <String, int>{};
  final offered = <String, int>{};
  var movesLeft = 0;
  for (final game in games) {
    for (final user in Side.values) {
      final manners = BotManners();
      final chances = <double>[];
      final last = game.positions.length - 1;
      int? end;
      var hasOffered = false;
      for (final (count, position) in game.positions.indexed.take(last)) {
        final chance = user == Side.white ? game.chances[count] : 1 - game.chances[count];
        if (position.turn == user) {
          chances.add(chance);
          if (!hasOffered && end == null && manners.offersDraw(position, chances)) {
            hasOffered = true;
            offered.update(_outcome(game, user), (count) => count + 1, ifAbsent: () => 1);
          }
        } else if (end == null && BotManners.looksLost(chances) && BotManners.isLost(chance)) {
          end = count;
          movesLeft += (last - count) ~/ 2;
          resigned.update(_outcome(game, user), (count) => count + 1, ifAbsent: () => 1);
        }
      }
    }
  }
  final resignations = resigned.values.fold(0, (sum, count) => sum + count);
  stdout
    ..writeln('${games.length} games')
    ..writeln('$resignations resignations. Without them, the user had $resigned.')
    ..writeln('They came ${(movesLeft / max(1, resignations)).round()} moves before the end.')
    ..writeln(
      '${offered.values.fold(0, (sum, count) => sum + count)} offers of a draw. When nobody took them, the '
      'user had $offered.',
    );
}

String _outcome(_Game game, Side user) => switch (game.result) {
  '1/2-1/2' => 'drawn',
  '1-0' => user == Side.white ? 'won' : 'lost',
  _ => user == Side.black ? 'won' : 'lost',
};

class _Judge {
  _Judge._(this._process, this._lines);

  static Future<_Judge> start(String path) async {
    final process = await Process.start(path, const []);
    final lines = process.stdout.transform(utf8.decoder).transform(const LineSplitter());
    process.stdin
      ..writeln('setoption name UCI_Chess960 value true')
      ..writeln('setoption name Hash value 32');
    return _Judge._(process, lines.asBroadcastStream());
  }

  final Process _process;
  final Stream<String> _lines;

  Future<_Game> judge(PgnGame<PgnNodeData> game) async {
    final positions = [PgnGame.startingPosition(game.headers)];
    final moves = <Move>[];
    for (final node in game.moves.mainline()) {
      final move = positions.last.parseSan(node.san)!;
      moves.add(positions.last.normalizeMove(move));
      positions.add(positions.last.play(move));
    }
    final chances = <double>[];
    for (final (count, position) in positions.indexed) {
      chances.add(
        position.isGameOver
            ? switch (position.outcome?.winner) {
                null => 0.5,
                final winner => winner == Side.white ? 1 : 0,
              }
            : await _chances(
                EngineTask(
                  start: positions.first,
                  moves: moves.take(count),
                  position: position,
                  lines: 1,
                  depth: 14,
                ),
              ),
      );
    }
    return (
      positions: positions,
      chances: chances,
      result: game.headers['Result']!,
      name: '${game.headers['White']} ${game.headers['Black']}',
    );
  }

  Future<double> _chances(EngineTask task) async {
    double? chances;
    final done = _lines.firstWhere((line) {
      if (readInfo(line, task.position.turn) case final info?) {
        chances = info.line.score.winningChances;
      }
      return line.startsWith('bestmove');
    });
    _process.stdin
      ..writeln(task.command)
      ..writeln('go depth ${task.limit.depth} movetime 1000');
    await done;
    return chances!;
  }

  void stop() => _process.stdin.writeln('quit');
}
