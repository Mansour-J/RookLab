import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/chess/played_move.dart';
import 'package:rooklab/chess/position_key.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/position_index.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/rating_history.dart';
import 'package:rooklab/storage/position_table.dart';

/// A game in the index, from the side of the person whom it is about.
final class PlayedGame {
  PlayedGame(this.game, {required this.side});

  final IndexedGame game;

  /// Null if it is not known whom the game is about.
  final Side? side;

  /// Where the ratings are from. Those of two sites have nothing to do with each other.
  GameSite? get site => GameSite.ofLink(game.link);

  /// Reading it takes a while, and filters ask for it again and again.
  late final GameSpeed? speed = GameSpeed.of(game.timeControl);

  int? get rating => switch (side) {
    Side.white => game.whiteRating,
    Side.black => game.blackRating,
    null => null,
  };
}

/// The games of a group that are in the index, by their keys there. This includes games that are not in the library.
/// Without a group, it is every game of the library.
final playedGamesProvider = Provider.autoDispose.family<Map<int, PlayedGame>, GameGroup?>((
  ref,
  group,
) {
  ref.watch(positionIndexProvider.select((it) => it.revision));
  final table = ref.watch(positionStoreProvider).table;
  final kept = table.readKept();
  final sides = group == null
      ? {for (final row in ref.watch(gameLibraryProvider)) row.id: row.userSide}
      : {for (final (:row, :side) in ref.watch(groupedGamesProvider(group))) row.id: side};
  final games = <int, PlayedGame>{
    for (final MapEntry(key: id, value: side) in sides.entries)
      if (kept[id] case final game?) game.key: PlayedGame(game, side: side),
  };
  if (group == null) return games;
  for (final GamesOfPlayer(:site, :name) in ref.watch(accountsProvider(group))) {
    for (final game in table.readLoaded(site.address, name)) {
      final isWhite = game.white?.toLowerCase() == name.toLowerCase();
      games[game.key] = PlayedGame(game, side: isWhite ? Side.white : Side.black);
    }
  }
  return games;
});

/// A game in which a position occurred: after how many moves of either side, and what was played then. That is null if
/// the game ended there, or if only its opening is known.
typedef FoundGame = ({PlayedGame played, int ply, NormalMove? move});

/// The games of a group in which a position occurred, the latest first. A game in which it occurred several times is
/// there several times.
final foundGamesProvider = Provider.autoDispose
    .family<List<FoundGame>, ({GameGroup? group, int position})>((ref, wanted) {
      final games = ref.watch(playedGamesProvider(wanted.group));
      final found = <FoundGame>[
        for (final (:game, :ply, :move)
            in ref.watch(positionStoreProvider).table.find(wanted.position))
          if (games[game] case final played?)
            (played: played, ply: ply, move: move == null ? null : readMove(move)),
      ];
      final order = [for (var i = 0; i < found.length; i++) i]
        ..sort((a, b) {
          final byDate = found[b].played.game.playedAt.compareTo(found[a].played.game.playedAt);
          return byDate != 0 ? byDate : a.compareTo(b);
        });
      return [for (final index in order) found[index]];
    });

extension FoundGames on Iterable<FoundGame> {
  /// Each game once, with the first time that the position occurred in it.
  List<FoundGame> get eachOnce {
    final first = <int, FoundGame>{};
    for (final found in this) {
      final key = found.played.game.key;
      if (first[key] case final other? when other.ply <= found.ply) continue;
      first[key] = found;
    }
    return first.values.toList();
  }

  /// The moves that were played in [position], those played most often first. A game counts once for each of them.
  /// Games without a result are left out.
  List<PlayedMove> movesIn(Position position) {
    final counts = <NormalMove, ({int white, int draws, int black})>{};
    final seen = <(int, NormalMove)>{};
    for (final (:played, :move, ply: _) in this) {
      if (move == null || !position.isLegal(move) || !seen.add((played.game.key, move))) continue;
      final (:white, :draws, :black) = counts[move] ?? (white: 0, draws: 0, black: 0);
      final result = switch (played.game.result) {
        '1-0' => (white: white + 1, draws: draws, black: black),
        '0-1' => (white: white, draws: draws, black: black + 1),
        '1/2-1/2' => (white: white, draws: draws + 1, black: black),
        _ => null,
      };
      if (result != null) counts[move] = result;
    }
    final moves = <PlayedMove>[
      for (final MapEntry(key: move, value: (:white, :draws, :black)) in counts.entries)
        (san: position.makeSan(move).$2, white: white, draws: draws, black: black),
    ];
    return moves..sort((a, b) {
      final byGames = b.games.compareTo(a.games);
      return byGames != 0 ? byGames : a.san.compareTo(b.san);
    });
  }
}

/// How many games of a player are only in the index.
final loadedCountProvider = Provider.autoDispose.family<int, GamesOfPlayer>((ref, player) {
  ref.watch(positionIndexProvider.select((it) => it.revision));
  return ref.watch(positionStoreProvider).table.readLoaded(player.site.address, player.name).length;
});

/// A line of ratings: those of one account at one speed.
typedef RatingLine = ({GamesOfPlayer account, GameSpeed speed, List<RatingPoint> points});

/// The ratings that are in the games of a group, one for each day, the oldest first.
final ratingsInGamesProvider = Provider.autoDispose.family<List<RatingLine>, GameGroup>((
  ref,
  group,
) {
  final games = ref.watch(playedGamesProvider(group)).values;
  final lines = <RatingLine>[];
  for (final account in ref.watch(accountsProvider(group))) {
    final name = account.name.toLowerCase();
    final days = <GameSpeed, Map<String, (String, int)>>{};
    for (final played in games) {
      final PlayedGame(:game, :side, :speed, :rating, :site) = played;
      final own = side == Side.white ? game.white : game.black;
      if (site != account.site || own?.toLowerCase() != name) continue;
      if ((speed, rating) case (final speed?, final rating?)) {
        final day = game.playedAt.split(' ').first;
        final ofSpeed = days.putIfAbsent(speed, () => {});
        // The last one of the day.
        if (ofSpeed[day] case (final time, _) when time.compareTo(game.playedAt) > 0) continue;
        ofSpeed[day] = (game.playedAt, rating);
      }
    }
    for (final speed in GameSpeed.values) {
      final points = [
        for (final MapEntry(key: day, value: (_, rating)) in (days[speed] ?? const {}).entries)
          if (DateTime.tryParse('${day.replaceAll('.', '-')}T00:00Z') case final day?)
            (day: day, rating: rating),
      ]..sort((a, b) => a.day.compareTo(b.day));
      if (points.isNotEmpty) lines.add((account: account, speed: speed, points: points));
    }
  }
  return lines;
});
