import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';

import '../../test/support/app.dart';
import '../../test/support/engine.dart';
import '../../test/support/games.dart';

/// Whose games they are. Neither site had a player of that name when the film was made.
const hero = 'CastleAndTea';

/// What time it is in the film. The camera lets it go by.
DateTime filmTime = DateTime(2026, 12, 28, 10);

/// The games of the [hero], the latest first. Maia played them against itself with different ratings, so
/// they have the mistakes that people make, and Stockfish 19 has gone through them all.
final List<FilmGame> filmGames = [
  for (final game in jsonDecode(File('tool/film/games.json').readAsStringSync()) as List<Object?>)
    FilmGame(game! as Map<String, Object?>),
];

/// The one with which the film begins.
FilmGame get lostGame => filmGames.first;

class FilmGame {
  FilmGame(this._json);

  final Map<String, Object?> _json;

  String get id => _json['id']! as String;
  String get white => _json['white']! as String;
  String get black => _json['black']! as String;
  String get result => _json['result']! as String;

  String get pgn => [
    '[Event "Rated game"]',
    '[Site "https://lichess.org/$id"]',
    '[Date "${_json['date']}"]',
    '[White "$white"]',
    '[Black "$black"]',
    '[Result "$result"]',
    '[WhiteElo "${_json['whiteRating']}"]',
    '[BlackElo "${_json['blackRating']}"]',
    '[TimeControl "${_json['timeControl']}"]',
    '',
    '${_json['moves']} $result\n',
  ].join('\n');

  /// As Lichess would send it.
  String get online => jsonEncode({
    'id': id,
    'variant': 'standard',
    'status': _json['status'],
    'createdAt': _json['at'],
    'players': {
      for (final side in Side.values)
        side.name: {
          'user': {'name': _json[side.name]},
          'rating': _json['${side.name}Rating'],
        },
    },
    'winner': ?switch (result) {
      '1-0' => 'white',
      '0-1' => 'black',
      _ => null,
    },
    'pgn': pgn,
  });

  late final Game game = readGame(pgn).game;

  late final GameAnalysis analysis = GameAnalysis.read(
    jsonEncode({'version': 1, 'depth': 16, 'positions': _json['positions']}),
  );
}

/// Lets Lichess answer for the [hero]: with the latest games, and with how the rating has changed.
void connect() {
  web.pages['https://lichess.org/api/games/user/'] = filmGames
      .map((game) => game.online)
      .take(40)
      .join('\n');
  final points = <String, List<List<int>>>{};
  for (final game in filmGames.reversed) {
    final [year, month, day] = [
      for (final part in (game._json['date']! as String).split('.')) int.parse(part),
    ];
    final minutes = int.parse((game._json['timeControl']! as String).split('+').first) ~/ 60;
    final rating = game._json[game.white == hero ? 'whiteRating' : 'blackRating']! as int;
    // Months begin with 0 there.
    (points[minutes < 8 ? 'Blitz' : 'Rapid'] ??= []).add([year, month - 1, day, rating]);
  }
  web.pages['https://lichess.org/api/user/${hero.toLowerCase()}/rating-history'] = jsonEncode([
    for (final MapEntry(:key, :value) in points.entries) {'name': key, 'points': value},
  ]);
}

extension FilmTester on WidgetTester {
  /// What the app knows.
  ProviderContainer get app => ProviderScope.containerOf(element(find.byType(Scaffold).first));

  /// The identifier of the latest game.
  String get firstGame => app.read(gameLibraryProvider).first.id;

  /// Gives the app what the [hero] has in it: [games] that are analysed. Returns their identifiers.
  List<String> keep(Iterable<FilmGame> games) {
    app.read(playersProvider.notifier)
      ..see(GameSite.lichess, hero)
      ..setIsUser(GameSite.lichess, hero, isUser: true);
    return [
      for (final FilmGame(:game, :analysis) in games)
        if (library.add([game], matchLinks: true, userName: hero) case [(:final id, isNew: _)])
          () {
            library.setAnalysis(id, game, analysis);
            return id;
          }(),
    ];
  }
}

/// Answers for the engine, in the time of the film.
///
/// It says nothing but the truth. What Stockfish thinks of the [filmGames] is in their file, and about
/// everything else this asks the program that `STOCKFISH` in the environment leads to. The answers stay in
/// build/film, so that it is only asked once.
class Engineer {
  Engineer(this._tester);

  final WidgetTester _tester;

  /// How much faster it answers than Stockfish did.
  double speed = 1;

  /// For how long Stockfish may think about a question that has no end.
  static const _patience = Duration(seconds: 8);

  /// How long it takes for each position of the [filmGames].
  static const _moment = 0.03;

  FakeEngine? _engine;

  /// How many of its commands this has dealt with.
  int _read = 0;

  String _lines = '1';
  String _skill = '20';
  String _position = '';

  /// What there is still to say about the current question, and when.
  List<(double, String)> _answer = [];
  double _time = 0;

  /// Has to be called for every picture, which is shown for this many [seconds].
  Future<void> work(double seconds) async {
    if (!_tester.app.read(engineProvider.exists)) return;
    if (!_tester.app.read(engineProvider).hasValue) return;
    if (!identical(_engine, engine)) {
      _engine = engine;
      _read = 0;
      _answer = [];
    }
    for (; _read < engine.commands.length; _read++) {
      switch (engine.commands[_read].split(' ')) {
        case ['setoption', 'name', 'MultiPV', 'value', final value]:
          _lines = value;
        case ['setoption', 'name', 'Skill', 'Level', 'value', final value]:
          _skill = value;
        case ['position', ...]:
          _position = engine.commands[_read];
        case ['stop']:
          _answer = [];
        case ['go', ...]:
          _time = 0;
          // The games file has only the best line.
          final known = _lines == '1' ? _known[_position] : null;
          _answer = known ?? await _ask(engine.commands[_read]);
      }
    }
    _time += seconds * speed;
    final due = _answer.takeWhile((said) => said.$1 <= _time).toList();
    _answer = _answer.sublist(due.length);
    for (final (_, line) in due) {
      if (line.startsWith('bestmove')) engine.isSearching = false;
      engine.say(line);
    }
  }

  /// What is known already, by the command that leads to the position.
  ///
  /// The film shows in a second what took Stockfish half a minute.
  static final Map<String, List<(double, String)>> _known = {
    for (final FilmGame(:game, :analysis) in filmGames)
      for (final (index, AnalysedPosition(:score, :line)) in analysis.positions.indexed)
        if (line.isNotEmpty)
          _commandFor(game, index): [
            (
              _moment,
              'info depth ${analysis.limit.depth} multipv 1 score ${_inUci(score, index.isEven ? Side.white : Side.black)} '
                  'pv ${line.map((move) => move.uci).join(' ')}',
            ),
            (_moment, 'bestmove ${line.first.uci}'),
          ],
  };

  /// All of the [filmGames] begin where games begin.
  static String _commandFor(Game game, int played) {
    final moves = game.toEnd().moves.take(played).toList();
    return EngineTask(
      start: game.start.position,
      moves: moves.map((node) => node.move),
      position: moves.isEmpty ? game.start.position : moves.last.position,
      lines: 1,
      depth: null,
    ).command;
  }

  /// An engine speaks for the side that has to move.
  static String _inUci(Score score, Side turn) => switch (score) {
    PawnScore(:final centipawns) => 'cp ${turn == Side.white ? centipawns : -centipawns}',
    MateScore(:final winner, :final moves) => 'mate ${winner == turn ? moves : -moves}',
  };

  static final _file = File('build/film/engine.json');

  Future<List<(double, String)>> _ask(String go) async {
    final question = '$_lines $_skill $go $_position';
    final answers = _file.existsSync()
        ? jsonDecode(_file.readAsStringSync()) as Map<String, Object?>
        : <String, Object?>{};
    var answer = answers[question] as List<Object?>?;
    if (answer == null) {
      answer = await _tester.runAsync(() => _askStockfish(go));
      // Another take may have asked something in the meantime.
      final latest = _file.existsSync()
          ? jsonDecode(_file.readAsStringSync()) as Map<String, Object?>
          : <String, Object?>{};
      _file.writeAsStringSync(jsonEncode({...latest, question: answer}));
    }
    return [
      for (final said in answer!)
        if (said case [final num time, final String line]) (time.toDouble(), line),
    ];
  }

  Future<List<Object?>> _askStockfish(String go) async {
    final stockfish = await Process.start(Platform.environment['STOCKFISH']!, []);
    final watch = Stopwatch();
    final said = <Object?>[];
    final isDone = Completer<void>();
    stockfish.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      if (line.startsWith('info depth') && line.contains(' pv ') || line.startsWith('bestmove')) {
        said.add([watch.elapsedMilliseconds / 1000, line]);
      }
      if (line.startsWith('bestmove')) isDone.complete();
    });
    for (final command in [
      'setoption name Threads value 4',
      'setoption name Hash value 128',
      'setoption name UCI_Chess960 value true',
      'setoption name MultiPV value $_lines',
      'setoption name Skill Level value $_skill',
      _position,
      go,
    ]) {
      stockfish.stdin.writeln(command);
    }
    watch.start();
    final timer = Timer(_patience, () => stockfish.stdin.writeln('stop'));
    await isDone.future;
    timer.cancel();
    stockfish.stdin.writeln('quit');
    await stockfish.exitCode;
    return said;
  }
}
