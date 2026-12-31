import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/report_kind.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/day_here.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/downloads.dart';
import '../support/engine.dart';

Game _game(String white, String black, [String moves = '1. e4 e5 2. Nf3 *']) =>
    readGame('[White "$white"]\n[Black "$black"]\n\n$moves').game;

const _onLichess = '[Site "https://lichess.org/aaaaaaaa"]\n';
const _onChessCom = '[Site "Chess.com"]\n[Link "https://www.chess.com/game/live/1"]\n';

void main() {
  late Database database;
  late ProviderContainer container;
  late FakeEngine fake;

  setUp(() async {
    storePreferences({});
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
    database = prepareDatabase(sqlite3.openInMemory());
    addTearDown(database.close);
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        preferencesProvider.overrideWithValue(await openPreferences()),
        builtInProvider.overrideWithValue(const {Download.stockfish}),
        downloadStoreProvider.overrideWithValue(FakeDownloads()),
        engineConnectorProvider.overrideWithValue(() async => fake = FakeEngine()),
      ],
    );
    addTearDown(container.dispose);
  });

  GameLibrary library() => container.read(gameLibraryProvider.notifier);
  GameAnalyser analyser() => container.read(gameAnalyserProvider.notifier);

  group('the library', () {
    test('keeps games with their variations and what is known about them', () {
      final game = readGame(
        '[Event "Club"]\n[Date "2026.12.25"]\n[White "Ada"]\n[Black "Bob"]\n\n'
        '1. e4 {good} e5 (1... c5) 2. Nf3 1/2-1/2',
      ).game;
      final [(:id, :isNew)] = library().add([game]);
      expect(isNew, isTrue);
      final row = container.read(gameLibraryProvider).single;
      expect(row.id, id);
      expect([row.white, row.black, row.event, row.date], ['Ada', 'Bob', 'Club', '2026.12.25']);
      expect([row.result, row.moves, row.isAnalysed], ['1/2-1/2', 3, false]);

      final read = library().read(id)!;
      expect(writePgn(read.game), writePgn(game));
      expect(read.analysis, isNull);
    });

    test('has the day of a game on this device, as the lists of the sites do', () {
      final moment = DateTime.utc(2025, 12, 25, 22);
      const day = '[Date "2025.12.25"]\n[UTCDate "2025.12.25"]\n';
      library().add([
        for (final tags in [
          '$day[UTCTime "22:00:00"]',
          day,
          '[Date "2025.12.24"]\n[UTCDate "????.??.??"]\n[UTCTime "22:00:00"]',
        ])
          readGame('[White "${tags.length}"]\n$tags\n\n1. e4 *').game,
      ]);
      final rows = container.read(gameLibraryProvider);
      expect(
        [for (final row in rows) row.date],
        [
          pgnDay(moment.toLocal()),
          // Without a time, nobody can tell.
          '2025.12.25',
          '2025.12.24',
        ],
      );
      // The game itself stays as the site has written it.
      expect(library().read(rows.first.id)!.game.tags['Date'], '2025.12.25');
    });

    test('has the latest games first, and keeps the order of those that came together', () async {
      library().add([_game('1', 'x'), _game('2', 'x')]);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      library().add([_game('3', 'x')]);
      expect(container.read(gameLibraryProvider).map((row) => row.white), ['3', '1', '2']);
    });

    test('has every game only once', () {
      final [first] = library().add([_game('A', 'B')]);
      final again = library().add([_game('A', 'B'), _game('A', 'B', '1. d4 *')]);
      expect(again.first, (id: first.id, isNew: false));
      expect(again.last.isNew, isTrue);
      expect(container.read(gameLibraryProvider), hasLength(2));
      // Without names too.
      library().add([Game().play(move('e2e4'))]);
      expect(library().add([Game().play(move('e2e4'))]).single.isNew, isFalse);
    });

    test('puts back what was deleted, with its analysis and in its place', () async {
      final [old, _] = library().add([_game('1', 'x'), _game('2', 'x')]);
      _analyse(library(), old.id);
      final before = container.read(gameLibraryProvider);
      final deleted = library().delete(old.id)!;
      expect(container.read(gameLibraryProvider).single.white, '2');
      expect(library().read(old.id), isNull);
      expect(library().delete(old.id), isNull);
      library().restore(deleted);
      expect(container.read(gameLibraryProvider).toSet(), before.toSet());
      expect(library().read(old.id)!.analysis, isNotNull);
    });

    test('remembers who the user is', () {
      final [first, second] = library().add([_game('Me', 'A'), _game('B', 'Me', '1. d4 *')]);
      library().setSide(first.id, Side.white);
      expect(library().row(first.id)!.userSide, Side.white);
      // Nothing changes for games that are there already.
      expect(library().row(second.id)!.userSide, isNull);

      final later = library().add([
        _game('C', 'Me', '1. c4 *'),
        _game('C', 'D', '1. c4 *'),
        _game('Me', 'Me', '1. c4 *'),
      ]);
      expect(later.map((it) => library().row(it.id)!.userSide), [Side.black, null, null]);
    });

    test('knows the user in games from files, if a player is the user', () {
      final players = container.read(playersProvider.notifier)
        ..see(GameSite.lichess, 'Ada')
        ..see(GameSite.lichess, 'Bob')
        ..setIsUser(GameSite.lichess, 'Ada', isUser: true);
      Side? sideIn(Game game) => library().row(library().add([game]).single.id)!.userSide;
      Game from(String site) => readGame('$site[White "Ada"]\n[Black "Cleo"]\n\n1. e4 *').game;

      expect(sideIn(_game('ADA', 'Cleo')), Side.white);
      expect(sideIn(_game('Bob', 'Ada')), Side.black);
      expect(sideIn(_game('Bob', 'Cleo')), isNull);
      expect(sideIn(from(_onLichess)), Side.white);

      // Who has the same name on another site may be somebody else.
      database.execute('DELETE FROM games');
      container.invalidate(gameLibraryProvider);
      expect(sideIn(from(_onChessCom)), isNull);
      players.setIsUser(GameSite.lichess, 'Ada', isUser: false);
      expect(sideIn(_game('Ada', 'Dan')), isNull);
    });

    test('finds the user in the games that were there before, but not on another site', () {
      final ids = [
        for (final tags in ['', _onLichess, _onChessCom])
          library().add([readGame('$tags[White "Cleo"]\n[Black "Ada"]\n\n1. e4 *').game]).single.id,
      ];
      library().setUser('ada', linkStart: GameSite.lichess.address);
      expect(ids.map((id) => library().row(id)!.userSide), [Side.black, Side.black, null]);
    });

    test('goes on without an analysis that cannot be read', () {
      final [(:id, isNew: _)] = library().add([_game('A', 'B')]);
      final errors = <FlutterErrorDetails>[];
      final original = FlutterError.onError;
      FlutterError.onError = errors.add;
      addTearDown(() => FlutterError.onError = original);
      final damaged = [
        'nonsense',
        '{"version":1,"depth":9,"positions":["12 e2e4"]}',
        '{"version":2,"kind":"deep","limit":"depth 9","positions":["12 e2e4"]}',
        '{"version":2,"kind":"other","limit":"depth 9","positions":["0"]}',
        '{"version":2,"kind":"deep","limit":"infinite","positions":["0"]}',
        '{"version":3}',
      ];
      for (final text in damaged) {
        database.execute('UPDATE games SET analysis = ?', [text]);
        expect(library().read(id)!.analysis, isNull, reason: text);
      }
      expect(errors, hasLength(damaged.length));
    });

    test('reads the analyses of version 1.9.0', () {
      final [(:id, isNew: _)] = library().add([_game('A', 'B', '1. e4 *')]);
      for (final (depth, kind) in [
        (12, ReportKind.quick),
        (16, ReportKind.quick),
        (20, ReportKind.deep),
      ]) {
        database.execute('UPDATE games SET analysis = ?', [
          '{"version":1,"depth":$depth,"positions":["31 e2e4 e7e5","w3 d7d5"]}',
        ]);
        final analysis = library().read(id)!.analysis!;
        expect((analysis.kind, analysis.limit), (kind, EngineLimit(depth: depth)));
        expect(analysis.positions.first.score, const PawnScore(31));
        expect(analysis.positions.first.line, [move('e2e4'), move('e7e5')]);
        expect(analysis.positions.last.score, const MateScore(Side.white, 3));
      }
    });
  });

  group('the analyser', () {
    /// Answers for the position that the engine is asked about.
    Future<void> answer(String line) async {
      fake
        ..report(16, [line])
        ..finish();
      await pumpEventQueue();
    }

    test('goes through a game from the end to the start', () async {
      final [(:id, isNew: _)] = library().add([_game('A', 'B')]);
      analyser().analyse([id]);
      await pumpEventQueue();
      expect(fake.position, endsWith('moves e2e4 e7e5 g1f3'));
      expect(fake.go, 'go depth 16');
      expect(container.read(gameAnalyserProvider).progressOf(id), 0);

      await answer('cp 20 pv b8c6');
      expect(container.read(gameAnalyserProvider).progressOf(id), 0.25);
      await answer('cp 20 pv g1f3');
      await answer('cp -20 pv e7e5');
      expect(library().row(id)!.isAnalysed, isFalse);
      await answer('cp 20 pv e2e4 e7e5');

      expect(container.read(gameAnalyserProvider).waiting, isEmpty);
      expect(fake.isClosed, isTrue);
      final row = library().row(id)!;
      expect(row.isAnalysed, isTrue);
      expect(row.whiteAccuracy, greaterThan(90));
      final analysis = library().read(id)!.analysis!;
      expect(analysis.positions.map((it) => it.score), const [
        PawnScore(20),
        PawnScore(20),
        PawnScore(20),
        PawnScore(-20),
      ]);
      expect(analysis.positions.first.line, [move('e2e4'), move('e7e5')]);
    });

    test('knows by itself how a finished game ends', () async {
      final [(:id, isNew: _)] = library().add([_game('A', 'B', '1. f3 e5 2. g4 Qh4# 0-1')]);
      analyser().analyse([id]);
      await pumpEventQueue();
      expect(fake.position, endsWith('moves f2f3 e7e5 g2g4'));
      for (var i = 0; i < 4; i++) {
        await answer('cp 0 pv a7a6');
      }
      final last = library().read(id)!.analysis!.positions.last;
      expect(last.score, const MateScore(Side.black, 0));
      expect(last.line, isEmpty);
    });

    test('does one game after the other, and skips those that are cancelled or deleted', () async {
      final ids = [
        for (final it in library().add([
          _game('1', 'x', '1. e4 *'),
          _game('2', 'x', '1. d4 *'),
          _game('3', 'x', '1. c4 *'),
          _game('4', 'x', '1. b4 *'),
        ]))
          it.id,
      ];
      analyser().analyse(ids);
      await pumpEventQueue();
      expect(fake.position, endsWith('moves e2e4'));
      analyser().cancel(ids[0]);
      analyser().cancel(ids[2]);
      await pumpEventQueue();
      expect(fake.position, endsWith('moves d2d4'));
      library().delete(ids[1]);
      await answer('cp 0 pv d7d5');
      await answer('cp 0 pv d2d4');
      expect(fake.position, endsWith('moves b2b4'));
      await answer('cp 0 pv d7d5');
      await answer('cp 0 pv b2b4');
      expect(library().row(ids[3])!.isAnalysed, isTrue);
      expect(library().row(ids[0])!.isAnalysed, isFalse);
      expect(library().row(ids[2])!.isAnalysed, isFalse);
    });

    test('asks a new engine when the settings change', () async {
      final [(:id, isNew: _)] = library().add([_game('A', 'B', '1. e4 *')]);
      analyser().analyse([id]);
      await pumpEventQueue();
      final first = fake;
      await container.read(enginePowerProvider.notifier).select(EnginePower.low);
      await pumpEventQueue();
      expect(first.isClosed, isTrue);
      expect(fake, isNot(first));
      expect(fake.position, endsWith('moves e2e4'));
      await answer('cp 0 pv d7d5');
      await answer('cp 0 pv e2e4');
      expect(library().row(id)!.isAnalysed, isTrue);
    });

    group('makes a report', () {
      const seconds = EngineLimit(time: Duration(seconds: 10));

      Future<String> addGame() async {
        await container.read(ReportKind.deep.limitProvider.notifier).select(seconds);
        return library().add([_game('A', 'B', '1. e4 *')]).single.id;
      }

      GameAnalysis? analysisOf(String id) => library().read(id)!.analysis;

      test('of the kind that the user has chosen, and remembers how it was made', () async {
        final id = await addGame();
        await container.read(reportKindProvider.notifier).select(ReportKind.deep);
        analyser().analyse([id]);
        await pumpEventQueue();
        expect(fake.go, 'go movetime 10000');
        await answer('cp 0 pv d7d5');
        await answer('cp 0 pv e2e4');
        expect((analysisOf(id)!.kind, analysisOf(id)!.limit), (ReportKind.deep, seconds));
      });

      test('of the other kind if somebody asks for that', () async {
        final id = await addGame();
        analyser().analyse([id], kind: ReportKind.deep);
        await pumpEventQueue();
        expect(fake.go, 'go movetime 10000');
      });

      test('that is deep instead of a quick one that is not finished', () async {
        final id = await addGame();
        analyser().analyse([id]);
        await pumpEventQueue();
        await answer('cp 0 pv d7d5');
        expect(container.read(gameAnalyserProvider).progressOf(id), 0.5);

        analyser().analyse([id], kind: ReportKind.deep);
        expect(container.read(gameAnalyserProvider).progressOf(id), 0);
        await pumpEventQueue();
        expect(fake.position, endsWith('moves e2e4'));
        expect(fake.go, 'go movetime 10000');
        // Those who analyse all of their games do not lose the deep one.
        analyser().analyse([id], kind: ReportKind.quick);
        await pumpEventQueue();
        await answer('cp 0 pv d7d5');
        await answer('cp 0 pv e2e4');
        expect(analysisOf(id)!.kind, ReportKind.deep);
        expect(container.read(gameAnalyserProvider).waiting, isEmpty);
      });

      test('that is deep for a game that still waits, and keeps its place', () async {
        final first = await addGame();
        final [second, third] = library().add([
          _game('2', 'x', '1. d4 *'),
          _game('3', 'x', '1. c4 *'),
        ]);
        analyser().analyse([first, second.id, third.id]);
        await pumpEventQueue();
        analyser().analyse([second.id], kind: ReportKind.deep);
        await pumpEventQueue();
        expect(container.read(gameAnalyserProvider).waiting, [first, second.id, third.id]);
        expect(fake.go, 'go depth 16');
        await answer('cp 0 pv d7d5');
        await answer('cp 0 pv e2e4');
        expect(fake.position, endsWith('moves d2d4'));
        expect(fake.go, 'go movetime 10000');
      });

      test('that is as good as before if a deep one is cancelled', () async {
        final id = await addGame();
        analyser().analyse([id]);
        await pumpEventQueue();
        await answer('cp 0 pv d7d5');
        await answer('cp 0 pv e2e4');
        analyser().analyse([id], kind: ReportKind.deep);
        await pumpEventQueue();
        analyser().cancel(id);
        await pumpEventQueue();
        expect(analysisOf(id)!.kind, ReportKind.quick);
        // And quick is quick again.
        analyser().analyse([id]);
        await pumpEventQueue();
        expect(fake.go, 'go depth 16');
      });

      test('with less from the moment that the app saves power', () async {
        final id = await addGame();
        analyser().analyse([id], kind: ReportKind.deep);
        await pumpEventQueue();
        await answer('cp 0 pv d7d5');
        expect(fake.go, 'go movetime 10000');
        await container.read(savesPowerProvider.notifier).select(true);
        await pumpEventQueue();
        // The position that the engine is at is finished as it began.
        await answer('cp 0 pv e2e4');
        expect(analysisOf(id)!.kind, ReportKind.deep);

        analyser().analyse([id]);
        await pumpEventQueue();
        expect(fake.commands, contains('setoption name Threads value 1'));
        expect(fake.go, 'go depth 16 movetime 5000');
        await answer('cp 0 pv d7d5');
        await answer('cp 0 pv e2e4');
        const limit = EngineLimit(depth: 16, time: Duration(seconds: 5));
        expect(analysisOf(id)!.limit, limit);
      });

      test('of the same kind when it is tried again', () async {
        final id = await addGame();
        analyser().analyse([id], kind: ReportKind.deep);
        await pumpEventQueue();
        fake.die();
        await pumpEventQueue();
        final AnalyserState(:failed, :kinds) = container.read(gameAnalyserProvider);
        expect(failed, id);
        expect(kinds, {id: ReportKind.deep});
      });
    });

    test('says when the engine breaks down, and can try again', () async {
      final [(:id, isNew: _)] = library().add([_game('A', 'B', '1. e4 *')]);
      analyser().analyse([id]);
      await pumpEventQueue();
      fake.die();
      await pumpEventQueue();
      expect(container.read(gameAnalyserProvider).failed, id);
      expect(container.read(gameAnalyserProvider).waiting, isEmpty);

      analyser().analyse([id]);
      await pumpEventQueue();
      expect(container.read(gameAnalyserProvider).failed, isNull);
      await answer('cp 0 pv d7d5');
      await answer('cp 0 pv e2e4');
      expect(library().row(id)!.isAnalysed, isTrue);
    });
  });

  group('the database', () {
    late Directory folder;
    setUp(() => folder = Directory.systemTemp.createTempSync('rooklab'));
    tearDown(() => folder.deleteSync(recursive: true));

    test('is still there when it is opened again', () {
      final path = '${folder.path}/test.db';
      openDatabaseFile(path)
        ..execute(
          "INSERT INTO games (id, pgn, result, moves, added_at, changed_at) VALUES ('a','','*',0,1,1)",
        )
        ..close();
      final again = openDatabaseFile(path);
      expect(again.select('SELECT id FROM games').single['id'], 'a');
      again.close();
    });

    test('starts empty if the file is damaged, and keeps the damaged file', () {
      final path = '${folder.path}/test.db';
      File(path).writeAsStringSync('This is not a database. ' * 100);
      final errors = <FlutterErrorDetails>[];
      final original = FlutterError.onError;
      FlutterError.onError = errors.add;
      addTearDown(() => FlutterError.onError = original);
      final database = openDatabaseFile(path);
      expect(database.select('SELECT * FROM games'), isEmpty);
      database.close();
      expect(errors, hasLength(1));
      expect(File('$path.unreadable').readAsStringSync(), startsWith('This is not'));
    });

    test('is not touched if a newer version of the app made it', () {
      final path = '${folder.path}/test.db';
      sqlite3.open(path)
        ..userVersion = 99
        ..close();
      expect(() => openDatabaseFile(path), throwsStateError);
      expect(File(path).existsSync(), isTrue);
    });

    test('forgets a change that fails halfway', () {
      expect(
        () => database.inTransaction(() {
          database.execute(
            "INSERT INTO games (id, pgn, result, moves, added_at, changed_at) VALUES ('a','','*',0,1,1)",
          );
          throw const FormatException();
        }),
        throwsFormatException,
      );
      expect(database.select('SELECT * FROM games'), isEmpty);
    });
  });

  test('a database of version 0.6.0 learns where its games were played', () {
    final old = sqlite3.openInMemory();
    addTearDown(old.close);
    prepareDatabase(old, upTo: 2);
    for (final (id, tags) in [
      ('lichess', '[Site "https://lichess.org/abcd1234"]\n[TimeControl "180+2"]'),
      ('api', '[Site "https://lichess.org/game/efgh5678"]'),
      ('study', '[Site "https://lichess.org/study/abcd1234/efgh5678"]'),
      (
        'chesscom',
        '[Site "Chess.com"]\n[TimeControl "600"]\n[Link "https://www.chess.com/game/live/12"]',
      ),
      ('other', '[Site "Paris"]'),
    ]) {
      old.execute(
        'INSERT INTO games (id, pgn, result, moves, added_at, changed_at) VALUES (?, ?, ?, 1, 1, 1)',
        [id, '$tags\n\n1. e4 *', '*'],
      );
    }
    prepareDatabase(old);
    expect(
      {for (final row in GameTable(old).readAll()) row.id: (row.link, row.timeControl)},
      {
        'lichess': ('https://lichess.org/abcd1234', '180+2'),
        'api': ('https://lichess.org/efgh5678', null),
        'study': (null, null),
        'chesscom': ('https://www.chess.com/game/live/12', '600'),
        'other': (null, null),
      },
    );
  });
}

void _analyse(GameLibrary library, String id) {
  final game = library.read(id)!.game;
  library.setAnalysis(
    id,
    game,
    GameAnalysis(
      limit: const EngineLimit(depth: 9),
      positions: [
        for (var i = 0; i <= game.toEnd().moves.length; i++) const AnalysedPosition(PawnScore(0)),
      ],
    ),
  );
}
