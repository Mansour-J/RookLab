import 'package:dartchess/dartchess.dart' show Side;
import 'package:rooklab/chess/game_speed.dart';

/// The sites that games can be loaded from.
enum GameSite {
  lichess('Lichess', 'https://lichess.org/'),
  chessCom('Chess.com', 'https://www.chess.com/');

  const GameSite(this.title, this.address);

  final String title;

  /// How the links to its games start.
  final String address;

  /// The site that a game with this address was played on.
  static GameSite? ofLink(String? link) =>
      values.where((site) => link?.startsWith(site.address) ?? false).firstOrNull;
}

typedef OnlinePlayer = ({String name, int? rating});

/// A finished game on one of the sites.
final class OnlineGame {
  const OnlineGame({
    required this.link,
    required this.white,
    required this.black,
    required this.winner,
    required this.timeControl,
    required this.playedAt,
    required this.pgn,
  });

  /// The address of the game, which no other game has.
  final String link;

  final OnlinePlayer white;
  final OnlinePlayer black;

  /// Null for a draw.
  final Side? winner;

  /// As in PGN.
  final String? timeControl;

  final DateTime playedAt;
  final String pgn;

  /// As in PGN.
  String get result => switch (winner) {
    Side.white => '1-0',
    Side.black => '0-1',
    null => '1/2-1/2',
  };

  GameSpeed? get speed => GameSpeed.of(timeControl);

  OnlinePlayer operator [](Side side) => side == Side.white ? white : black;

  /// The side that [name] played.
  Side? sideOf(String name) =>
      Side.values.where((side) => this[side].name.toLowerCase() == name.toLowerCase()).firstOrNull;
}

/// Some games of a player, the latest first.
typedef GamesPage = ({
  List<OnlineGame> games,

  /// Where to go on for older games. Null if there are none.
  String? next,
});

enum OnlineProblem { noSuchPlayer, notConnected, tooManyRequests, siteFailed }

/// Why nothing could be loaded.
final class OnlineException implements Exception {
  const OnlineException(this.problem);

  final OnlineProblem problem;

  @override
  String toString() => 'OnlineException: ${problem.name}';
}
