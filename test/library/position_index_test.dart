import 'dart:io';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chess/played_move.dart';
import 'package:rooklab/chess/position_key.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/opening_loader.dart';
import 'package:rooklab/library/played_games.dart';
import 'package:rooklab/library/position_index.dart';
import 'package:rooklab/online/game_source.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/position_table.dart';
import 'package:sqlite3/sqlite3.dart';

Game _game(String moves, {String white = 'Ada', String black = 'Bob', String tags = ''}) =>
    readGame('[White "$white"]\n[Black "$black"]\n$tags\n$moves').game;

Position _after(String moves) {
  Position position = Chess.initial;
  for (final san in moves.split(' ')) {
    position = position.play(position.parseSan(san)!);
  }
  return position;
}

OnlineGame _online(
  int number, {
  String white = 'Ada',
  String moves = '1. e4 e5 2. Nf3',
  int? rating = 1500,
  Side? winner = Side.white,
}) => OnlineGame(
  link: 'https://lichess.org/${'$number'.padLeft(8, '0')}',
  white: (name: white, rating: rating),
  black: (name: 'Bob', rating: 1400),
  winner: winner,
  timeControl: '180+2',
  playedAt: DateTime.utc(2026, 1, 1).add(Duration(days: number)),
  pgn: '[White "$white"]\n[Black "Bob"]\n\n$moves *',
);

const _ada = GamesOfPlayer(GameSite.lichess, 'ada');

void main() {
  late Database database;
  late Directory folder;

  /// What the site answers for each page. The first is the page without an address.
  final pages = <String?, GamesPage>{};
  final asked = <String?>[];
  late void Function() onAsk;
  OnlineProblem? problem;

  ProviderContainer open() {
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        loadGamesProvider.overrideWithValue((site, name, {from}) async {
          asked.add(from);
          onAsk();
          if (problem case final problem?) throw OnlineException(problem);
          return pages[from]!;
        }),
      ],
    );
    addTearDown(container.dispose);
    container.listen(positionIndexProvider, (_, _) {});
    return container;
  }

  setUp(() {
    folder = Directory.systemTemp.createTempSync('positions');
    addTearDown(() => folder.deleteSync(recursive: true));
    database = openTemporaryDatabase();
    // The folder is removed after this.
    addTearDown(() => database.close());
    pages.clear();
    asked.clear();
    onAsk = () {};
    problem = null;
  });

  Future<void> settle(ProviderContainer container) async {
    // Isolates take real time.
    for (var i = 0; i < 400; i++) {
      await Future<void>.delayed(Duration.zero);
      final ids = container.read(gameLibraryProvider).map((it) => it.id).toSet();
      final state = container.read(positionIndexProvider);
      final table = container.read(positionStoreProvider).table;
      if (state.isComplete && setEquals(ids, table.readIds())) break;
      if (i > 20) await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    await Future<void>.delayed(Duration.zero);
  }

  List<FoundGame> find(ProviderContainer container, Position position, [GameGroup? group]) {
    final wanted = foundGamesProvider((group: group, position: positionKey(position)));
    container.listen(wanted, (_, _) {});
    return container.read(wanted);
  }

  test('finds a position by any order of moves, and says when it was there', () async {
    final container = open();
    container.read(gameLibraryProvider.notifier).add([
      _game('1. d4 Nf6 2. c4 e6 3. Nf3 d5 *'),
      _game('1. Nf3 Nf6 2. c4 e6 3. d4 b6 *'),
      _game('1. e4 e5 *'),
    ]);
    await settle(container);
    final position = _after('d4 Nf6 c4 e6 Nf3');
    final found = find(container, position);
    expect(found.map((it) => it.ply), [5, 5]);
    // They have no result, so they say nothing about the moves.
    expect(found.movesIn(position), isEmpty);
    expect(find(container, _after('e4 e5')).single.move, isNull);
    expect(find(container, _after('a4')), isEmpty);
  });

  test('finds games of Chess960 and from other positions', () async {
    final container = open();
    final start = Chess960.start(0);
    const fen = '4k3/8/8/3pP3/8/8/8/4K3 w - d6 0 2';
    container.read(gameLibraryProvider.notifier).add([
      Game(start).play(
        start.legalMoves.entries
            .expand((it) => it.value.squares.map((to) => NormalMove(from: it.key, to: to)))
            .first,
      ),
      _game('2. exd6 *', tags: '[SetUp "1"]\n[FEN "$fen"]\n'),
    ]);
    await settle(container);
    expect(find(container, start).single.ply, 0);
    expect(find(container, Chess.fromSetup(Setup.parseFen(fen))).single.move?.uci, 'e5d6');
    expect(find(container, Chess.initial), isEmpty);
  });

  test('counts how games ended, and a move only once for each game', () async {
    final container = open();
    container.read(gameLibraryProvider.notifier).add([
      _game('1. Nf3 Nf6 2. Ng1 Ng8 3. Nf3 1-0'),
      _game('1. Nf3 d5 0-1'),
      _game('1. e4 e5 1/2-1/2'),
      _game('1. e4 c5 *'),
    ]);
    await settle(container);
    final found = find(container, Chess.initial);
    expect(found, hasLength(5));
    expect(found.eachOnce, hasLength(4));
    expect(found.eachOnce.map((it) => it.ply).toSet(), {0});
    expect(found.movesIn(Chess.initial), [
      (san: 'Nf3', white: 1, draws: 0, black: 1),
      (san: 'e4', white: 0, draws: 1, black: 0),
    ]);
    expect(found.movesIn(Chess.initial).first.games, 2);
  });

  test('forgets a deleted game, and knows it again when it is put back', () async {
    final container = open();
    final library = container.read(gameLibraryProvider.notifier);
    final [(:id, isNew: _), _] = library.add([_game('1. e4 *'), _game('1. d4 *')]);
    await settle(container);
    final deleted = library.delete(id)!;
    await settle(container);
    expect(find(container, _after('e4')), isEmpty);
    final table = container.read(positionStoreProvider).table;
    expect(table.find(positionKey(_after('e4'))), isEmpty);
    expect(table.find(positionKey(_after('d4'))), hasLength(1));
    library.restore(deleted);
    await settle(container);
    expect(find(container, _after('e4')).single.played.game.id, id);
  });

  test('takes in what a backup brings', () async {
    final container = open();
    await settle(container);
    database.execute(
      'INSERT INTO games (id, pgn, result, moves, added_at, changed_at) '
      "VALUES ('x', '1. c4 1-0', '1-0', 1, 1, 1)",
    );
    container.read(restoredProvider.notifier).add();
    await settle(container);
    expect(find(container, _after('c4')), hasLength(1));
  });

  test('a game that cannot be read does not stop the others, and is not tried again', () async {
    database
      ..execute(
        'INSERT INTO games (id, pgn, result, moves, added_at, changed_at) '
        "VALUES ('x', '[FEN \"nonsense\"]\n\n1. e4 *', '*', 1, 1, 1)",
      )
      ..execute(
        'INSERT INTO games (id, pgn, result, moves, added_at, changed_at) '
        "VALUES ('y', '1. e4 *', '*', 1, 1, 1)",
      );
    final container = open();
    await settle(container);
    expect(container.read(positionStoreProvider).table.readIds(), {'x', 'y'});
    expect(find(container, _after('e4')).single.played.game.id, 'y');
  });

  group('in a file', () {
    late File file;

    setUp(() {
      database = openDatabaseFile('${folder.path}/rooklab.db');
      file = File('${folder.path}/positions.db');
    });

    Future<void> addAndClose() async {
      final container = open();
      container.read(gameLibraryProvider.notifier).add([_game('1. e4 1-0'), _game('1. d4 1-0')]);
      await settle(container);
      expect(find(container, _after('e4')), hasLength(1));
      container.dispose();
    }

    test('is still there after the app was closed, next to the database', () async {
      await addAndClose();
      expect(file.existsSync(), isTrue);
      final container = open();
      expect(container.read(positionStoreProvider).table.readIds(), hasLength(2));
      expect(find(container, _after('e4')), hasLength(1));
    });

    test('is made again when it is gone, or from another version', () async {
      await addAndClose();
      file.deleteSync();
      var container = open();
      await settle(container);
      expect(find(container, _after('e4')), hasLength(1));
      container.dispose();
      sqlite3.open(file.path)
        ..execute('PRAGMA user_version = 99')
        ..close();
      container = open();
      expect(container.read(positionStoreProvider).table.readIds(), isEmpty);
      await settle(container);
      expect(find(container, _after('e4')), hasLength(1));
    });

    test('is finished when the app was closed half way', () async {
      await addAndClose();
      sqlite3.open(file.path)
        ..execute('DELETE FROM games WHERE key = 1')
        ..close();
      final container = open();
      await settle(container);
      expect(find(container, Chess.initial), hasLength(2));
    });

    test('is made again when it is damaged', () async {
      await addAndClose();
      final before = FlutterError.onError;
      final reported = <FlutterErrorDetails>[];
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = before);
      file.writeAsStringSync('This is no database. ' * 200);
      final container = open();
      await settle(container);
      expect(find(container, _after('e4')), hasLength(1));
      expect(reported, hasLength(1));
      FlutterError.onError = before;
    });

    test('is made again when that shows only later', () async {
      final before = FlutterError.onError;
      final reported = <FlutterErrorDetails>[];
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = before);
      final container = open();
      await settle(container);
      sqlite3.open(file.path)
        ..execute('DROP TABLE positions')
        ..close();
      container.read(gameLibraryProvider.notifier).add([_game('1. e4 1-0')]);
      await settle(container);
      expect(reported, hasLength(1));
      expect(find(container, _after('e4')), hasLength(1));
      FlutterError.onError = before;
    });

    test('lasts until the app closes if there cannot be a file', () {
      final before = FlutterError.onError;
      FlutterError.onError = (_) {};
      addTearDown(() => FlutterError.onError = before);
      Directory(file.path).createSync();
      final store = PositionStore(file.path);
      expect(store.path, isNull);
      expect(store.table.readIds(), isEmpty);
      store.close();
      FlutterError.onError = before;
    });
  });

  group('loading games for the openings', () {
    Future<OpeningLoading> load(ProviderContainer container) async {
      await container.read(openingLoaderProvider(_ada).notifier).load();
      return container.read(openingLoaderProvider(_ada));
    }

    test('keeps them out of the library, and only the opening of each', () async {
      final container = open();
      final long = List.generate(
        30,
        (i) => '${i + 1}. ${i.isEven ? 'Nf3 Nf6' : 'Ng1 Ng8'}',
      ).join(' ');
      pages[null] = (
        games: [
          _online(1, moves: long),
          _online(2),
        ],
        next: null,
      );
      final state = await load(container);
      expect((state.count, state.isLoading, state.isAtEnd), (2, false, true));
      expect(container.read(gameLibraryProvider), isEmpty);
      expect(container.read(loadedCountProvider(_ada)), 2);
      final found = find(container, Chess.initial, _ada);
      expect(found.map((it) => it.ply).reduce((a, b) => a > b ? a : b), 40);
      expect(found.first.played.side, Side.white);
      expect(found.first.played.speed, GameSpeed.blitz);
      expect(found.first.played.rating, 1500);
      // They are nobody else's, and not in the library.
      expect(find(container, Chess.initial), isEmpty);
      expect(find(container, Chess.initial, const OtherGames()), isEmpty);
    });

    test('stops after 500 and goes on there, also after a restart', () async {
      database = openDatabaseFile('${folder.path}/rooklab.db');
      var container = open();
      for (var page = 0; page < 12; page++) {
        pages[page == 0 ? null : '$page'] = (
          games: [for (var i = 0; i < 50; i++) _online(1000 - page * 50 - i)],
          next: page == 11 ? null : '${page + 1}',
        );
      }
      final first = await load(container);
      expect((first.count, first.isAtEnd, asked.length), (500, false, 10));
      container.dispose();
      asked.clear();

      container = open();
      final second = await load(container);
      // Looks for new ones first, finds none, and jumps to where it stopped.
      expect(asked, [null, '10', '11']);
      expect((second.count, second.isAtEnd), (100, true));
      expect(container.read(openingLoaderProvider(_ada)).isAtEnd, isTrue);
    });

    test('finds what was played since, without a gap', () async {
      database = openDatabaseFile('${folder.path}/rooklab.db');
      final container = open();
      pages[null] = (games: [_online(1)], next: null);
      await load(container);
      container.dispose();
      final later = open();
      pages[null] = (games: [_online(4), _online(3)], next: 'a');
      pages['a'] = (games: [_online(2), _online(1)], next: null);
      expect((await load(later)).count, 3);
      expect(later.read(loadedCountProvider(_ada)), 4);
    });

    test('can be stopped, and keeps what arrived', () async {
      final container = open();
      pages[null] = (games: [_online(2)], next: 'a');
      pages['a'] = (games: [_online(1)], next: null);
      onAsk = container.read(openingLoaderProvider(_ada).notifier).stop;
      final state = await load(container);
      expect((state.count, state.isLoading, state.isAtEnd), (1, false, false));
      onAsk = () {};
      expect((await load(container)).isAtEnd, isTrue);
      expect(asked, [null, 'a']);
    });

    test('says what went wrong, and keeps what arrived before', () async {
      final container = open();
      pages[null] = (games: [_online(2)], next: 'a');
      onAsk = () {
        if (asked.length == 2) problem = OnlineProblem.tooManyRequests;
      };
      final state = await load(container);
      expect((state.count, state.problem), (1, OnlineProblem.tooManyRequests));
      expect(container.read(loadedCountProvider(_ada)), 1);
    });

    test('a player without games is no problem', () async {
      final container = open();
      pages[null] = (games: [], next: null);
      final state = await load(container);
      expect((state.count, state.isAtEnd, state.problem), (0, true, null));
    });

    test('a game that comes into the library later counts once', () async {
      final container = open();
      pages[null] = (games: [_online(1)], next: null);
      await load(container);
      container.read(gameLibraryProvider.notifier).add([
        _game('1. e4 e5 2. Nf3 1-0', tags: '[Site "https://lichess.org/00000001"]\n'),
      ]);
      await settle(container);
      expect(container.read(loadedCountProvider(_ada)), 0);
      final found = find(container, _after('e4'), _ada);
      expect(found.single.played.game.id, isNotNull);
      // Asking again does not bring it back.
      await container.read(openingLoaderProvider(_ada).notifier).load();
      expect(container.read(loadedCountProvider(_ada)), 0);
    });

    test('reports it if they cannot be written', () async {
      final before = FlutterError.onError;
      final reported = <FlutterErrorDetails>[];
      FlutterError.onError = reported.add;
      addTearDown(() => FlutterError.onError = before);
      database = openDatabaseFile('${folder.path}/rooklab.db');
      final container = open();
      await settle(container);
      pages[null] = (games: [_online(1)], next: null);
      onAsk = () => sqlite3.open('${folder.path}/positions.db')
        ..execute('DROP TABLE positions')
        ..close();
      final state = await load(container);
      expect((state.isLoading, state.count), (false, 0));
      expect(reported, hasLength(1));
      FlutterError.onError = before;
    });
  });

  group('people with several accounts', () {
    const bob = GamesOfPlayer(GameSite.chessCom, 'Bobby');

    test('have their games together until they are separated', () async {
      final container = open();
      final players = container.read(playersProvider.notifier)
        ..see(GameSite.lichess, 'Ada')
        ..see(GameSite.chessCom, 'Bobby');
      container.read(gameLibraryProvider.notifier).add([
        _game('1. e4 1-0', tags: '[Site "https://lichess.org/00000001"]\n'),
        _game(
          '1. d4 1-0',
          white: 'X',
          black: 'bobby',
          tags: '[Link "https://www.chess.com/game/1"]\n',
        ),
        _game('1. c4 1-0'),
      ]);
      final people = container.read(peopleProvider.notifier);
      final person = people.join([_ada, bob]);
      container.listen(groupedGamesProvider(person), (_, _) {});
      expect(container.read(wholePersonProvider(_ada)), person);
      expect(container.read(groupedGamesProvider(person)).map((it) => it.side), [
        Side.white,
        Side.black,
      ]);
      expect(container.read(groupNameProvider(person)), 'Bobby / Ada');
      await settle(container);
      expect(find(container, Chess.initial, person), hasLength(2));

      // Whoever turns out to be the user has them in another way.
      players.setIsUser(GameSite.lichess, 'Ada', isUser: true);
      expect(container.read(accountsOfPeopleProvider), isEmpty);
      expect(container.read(accountsProvider(const UserGames())), [_ada]);
      players.setIsUser(GameSite.lichess, 'Ada', isUser: false);

      final restore = players.delete(container.read(playersProvider).first);
      expect(container.read(wholePersonProvider(_ada)), isA<GamesOfPlayer>());
      restore();
      expect(container.read(wholePersonProvider(_ada)), person);

      people.separate([_ada, bob]);
      expect(container.read(accountsProvider(person)), isEmpty);
      expect(container.read(groupNameProvider(person)), isNull);
      expect(container.read(groupedGamesProvider(_ada)), hasLength(1));
    });
  });

  test('knows the last rating of each day, apart for each account and speed', () async {
    final container = open();
    container.read(playersProvider.notifier)
      ..see(GameSite.lichess, 'Ada')
      ..setIsUser(GameSite.lichess, 'Ada', isUser: true);
    String tags(int number, String date, String? time, String rating, String control) =>
        '[Site "https://lichess.org/0000000$number"]\n[UTCDate "$date"]\n'
        '${time == null ? '' : '[UTCTime "$time"]\n'}[WhiteElo "$rating"]\n'
        '[TimeControl "$control"]\n';
    container.read(gameLibraryProvider.notifier).add([
      _game('1. e4 1-0', tags: tags(1, '2026.01.02', '12:00:00', '1520', '180+0')),
      _game('1. e4 1-0', tags: tags(2, '2026.01.02', '10:00:00', '1510', '180+0')),
      _game('1. e4 1-0', tags: tags(3, '2026.01.01', null, '1500', '180+0')),
      _game('1. e4 1-0', tags: tags(4, '2026.01.01', null, '1700', '900+0')),
      _game('1. e4 1-0', tags: tags(5, '????.??.??', null, '1900', '900+0')),
      _game('1. e4 1-0', tags: tags(6, '2026.01.01', null, '?', '60+0')),
    ]);
    await settle(container);
    for (final group in [_ada, const UserGames()]) {
      container.listen(ratingsInGamesProvider(group), (_, _) {});
      final lines = container.read(ratingsInGamesProvider(group));
      expect(lines.map((it) => (it.speed, it.points.map((point) => point.rating).join(' '))), [
        (GameSpeed.blitz, '1500 1520'),
        (GameSpeed.rapid, '1700'),
      ]);
    }
  });
}
