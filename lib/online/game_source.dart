import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game_link.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';

/// Loads the games of [name], the latest first. [from] is the `next` of the page before.
typedef LoadGames = Future<GamesPage> Function(GameSite site, String name, {String? from});

final loadGamesProvider = Provider<LoadGames>((ref) {
  final getText = ref.watch(getTextProvider);
  return (site, name, {from}) async {
    try {
      return switch (site) {
        GameSite.lichess => await _fromLichess(getText, name, from),
        GameSite.chessCom => await _fromChessCom(getText, name, from),
      };
    } on FormatException {
      throw const OnlineException(OnlineProblem.siteFailed);
    } on TypeError {
      // The answer is not what the site describes.
      throw const OnlineException(OnlineProblem.siteFailed);
    }
  };
});

/// How many games to ask Lichess for at once. It sends about twenty in a second.
const _pageSize = 50;

/// See https://lichess.org/api#tag/Games/operation/apiGamesUser. [until] is a time in milliseconds.
Future<GamesPage> _fromLichess(GetText getText, String name, String? until) async {
  final text = await getText(
    Uri.https('lichess.org', '/api/games/user/$name', {
      'max': '$_pageSize',
      'pgnInJson': 'true',
      'clocks': 'false',
      'evals': 'false',
      'opening': 'true',
      'until': ?until,
    }),
    accept: 'application/x-ndjson',
  );
  final all = [
    for (final line in const LineSplitter().convert(text))
      if (line.trim().isNotEmpty) jsonDecode(line) as Map<String, dynamic>,
  ];
  return (
    games: [
      for (final game in all)
        if (game
            case {
              'id': final String id,
              'variant': 'standard',
              'players': {
                'white': final Map<String, dynamic> white,
                'black': final Map<String, dynamic> black,
              },
              'createdAt': final int createdAt,
              'pgn': final String pgn,
              // Not those that are still being played, or that never began.
              'status': final String status,
            }
            when !const {'created', 'started', 'aborted', 'noStart'}.contains(status))
          OnlineGame(
            link: 'https://lichess.org/$id',
            white: _lichessPlayer(white, pgn, 'White'),
            black: _lichessPlayer(black, pgn, 'Black'),
            winner: Side.values.where((side) => side.name == game['winner']).firstOrNull,
            timeControl: _tag(pgn, 'TimeControl'),
            playedAt: DateTime.fromMillisecondsSinceEpoch(createdAt),
            pgn: pgn,
          ),
    ],
    next: all.length < _pageSize ? null : '${(all.last['createdAt'] as int) - 1}',
  );
}

/// The computer, and players without an account, only have a name in the PGN.
OnlinePlayer _lichessPlayer(Map<String, dynamic> player, String pgn, String tag) => (
  name: switch (player) {
    {'user': {'name': final String name}} => name,
    _ => _tag(pgn, tag) ?? '?',
  },
  rating: player['rating'] as int?,
);

/// See https://www.chess.com/news/view/published-data-api. There is a list for each month; [month] is
/// the address of one.
Future<GamesPage> _fromChessCom(GetText getText, String name, String? month) async {
  final player = Uri.encodeComponent(name.toLowerCase());
  final answer = jsonDecode(
    await getText(Uri.parse('https://api.chess.com/pub/player/$player/games/archives')),
  ) as Map<String, dynamic>;
  final months = (answer['archives'] as List<dynamic>).cast<String>();
  var index = month == null ? months.length - 1 : months.indexOf(month);
  final games = <OnlineGame>[];
  // A month can be without games that count, but there is no end to looking either.
  for (var looked = 0; index >= 0 && games.isEmpty && looked < 6; index--, looked++) {
    final address = Uri.parse(months[index]);
    // The address comes from the answer, and nothing else should ever be asked.
    if (address.scheme != 'https' || address.host != 'api.chess.com') {
      throw const FormatException('Not an address of Chess.com');
    }
    final page = jsonDecode(await getText(address)) as Map<String, dynamic>;
    for (final game in (page['games'] as List<dynamic>).reversed) {
      if (game case {
        'url': final String link,
        'rules': 'chess',
        'pgn': final String pgn,
        'end_time': final int endTime,
        'white': {'username': final String white, 'result': final String whiteResult},
        'black': {'username': final String black, 'result': final String blackResult},
      }) {
        games.add(
          OnlineGame(
            // The list has another address than the game itself, which is what the library knows.
            link: linkOf({'Link': ?_tag(pgn, 'Link')}) ?? link,
            white: (name: white, rating: _rating(game, 'white')),
            black: (name: black, rating: _rating(game, 'black')),
            winner: whiteResult == 'win'
                ? Side.white
                : blackResult == 'win'
                ? Side.black
                : null,
            timeControl: _tag(pgn, 'TimeControl'),
            playedAt: DateTime.fromMillisecondsSinceEpoch(endTime * 1000),
            pgn: pgn,
          ),
        );
      }
    }
  }
  return (games: games, next: index < 0 ? null : months[index]);
}

int? _rating(Map<dynamic, dynamic> game, String side) =>
    (game[side] as Map<String, dynamic>)['rating'] as int?;

String? _tag(String pgn, String name) => RegExp('\\[$name "([^"]*)"\\]').firstMatch(pgn)?[1];
