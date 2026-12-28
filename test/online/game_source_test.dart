import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/online/game_source.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';

import '../support/web.dart';

void main() {
  late FakeWeb web;
  late LoadGames load;
  setUp(() {
    web = FakeWeb();
    final container = ProviderContainer(
      overrides: [getTextProvider.overrideWithValue(web.getText)],
    );
    addTearDown(container.dispose);
    load = container.read(loadGamesProvider);
  });

  final failsToMakeSense = throwsA(
    isA<OnlineException>().having((it) => it.problem, 'problem', OnlineProblem.siteFailed),
  );

  group('Lichess', () {
    const address = 'https://lichess.org/api/games/user/';

    test('gives the finished games of standard chess', () async {
      web.pages[address] = [
        lichessGame(id: 'aaaaaaaa'),
        lichessGame(id: 'bbbbbbbb', variant: 'atomic'),
        lichessGame(id: 'cccccccc', status: 'started'),
        lichessGame(id: 'dddddddd', winner: null, timeControl: '1/86400'),
        '',
      ].join('\n');
      final (:games, :next) = await load(GameSite.lichess, 'ada');
      expect(games.map((game) => game.link), [
        'https://lichess.org/aaaaaaaa',
        'https://lichess.org/dddddddd',
      ]);
      final OnlineGame(:white, :winner, :speed) = games.first;
      expect((white, winner, speed), ((name: 'Ada', rating: 1512), Side.white, GameSpeed.blitz));
      expect(games.first.sideOf('BOB'), Side.black);
      expect((games.last.result, games.last.speed), ('1/2-1/2', GameSpeed.correspondence));
      expect(next, isNull);
      expect(web.asked.single.path, '/api/games/user/ada');
    });

    test('has the names of players without an account from the text', () async {
      final game = jsonDecode(lichessGame(id: 'aaaaaaaa', black: 'lichess AI level 3')) as Map;
      (game['players'] as Map)['black'] = {'aiLevel': 3};
      web.pages[address] = jsonEncode(game);
      final (:games, next: _) = await load(GameSite.lichess, 'ada');
      expect(games.single.black, (name: 'lichess AI level 3', rating: null));
      expect(games.single.sideOf('ada'), Side.white);
    });

    test('goes on before the last game', () async {
      web.pages[address] = [
        for (var i = 0; i < 50; i++)
          lichessGame(id: 'game${1000 + i}', createdAt: 1766700000000 - i),
      ].join('\n');
      final (games: _, :next) = await load(GameSite.lichess, 'ada');
      expect(next, '${1766700000000 - 50}');
      await load(GameSite.lichess, 'ada', from: next);
      expect(web.asked.last.queryParameters['until'], next);
    });

    test('that sends something else is an error', () async {
      web.pages[address] = '<html>Down for maintenance</html>';
      await expectLater(load(GameSite.lichess, 'ada'), failsToMakeSense);
    });
  });

  group('Chess.com', () {
    const player = 'https://api.chess.com/pub/player/ada/games';
    void addMonth(String month, List<Map<String, Object>> games) =>
        web.pages['$player/$month'] = jsonEncode({'games': games});

    test('gives the games of one month after the other, the latest first', () async {
      web.pages['$player/archives'] = jsonEncode({
        'archives': ['$player/2025/09', '$player/2025/11', '$player/2025/12'],
      });
      addMonth('2025/09', [chessComGame(id: 1)]);
      addMonth('2025/11', [
        chessComGame(id: 2, whiteResult: 'resigned', blackResult: 'win'),
        chessComGame(id: 3, whiteResult: 'agreed', blackResult: 'agreed'),
      ]);
      // Nothing that counts, so it goes on by itself.
      addMonth('2025/12', [chessComGame(id: 4, rules: 'chess960')]);

      final (:games, :next) = await load(GameSite.chessCom, 'Ada');
      expect(games.map((game) => (game.link, game.result)), [
        ('https://www.chess.com/game/live/uuid-3', '1/2-1/2'),
        ('https://www.chess.com/game/live/uuid-2', '0-1'),
      ]);
      expect(games.first.speed, GameSpeed.rapid);
      final older = await load(GameSite.chessCom, 'Ada', from: next);
      expect(older.games.single.link, 'https://www.chess.com/game/live/uuid-1');
      expect(older.next, isNull);
    });

    test('has players without games', () async {
      web.pages['$player/archives'] = '{"archives": []}';
      expect((await load(GameSite.chessCom, 'ada')).games, isEmpty);
    });

    test('cannot send the app to another address', () async {
      web.pages['$player/archives'] = '{"archives": ["https://example.org/games/2025/12"]}';
      await expectLater(load(GameSite.chessCom, 'ada'), failsToMakeSense);
      expect(web.asked, hasLength(1));
    });

    test('that sends something else is an error', () async {
      web.pages['$player/archives'] = '{"message": "Hello"}';
      await expectLater(load(GameSite.chessCom, 'ada'), failsToMakeSense);
    });
  });
}
