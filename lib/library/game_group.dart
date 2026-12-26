import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/game_table.dart';

/// Games in the library that belong together, because they are about the same person.
sealed class GameGroup {
  const GameGroup();
}

/// All games of which the user has said which side they played, wherever that was.
final class UserGames extends GameGroup {
  const UserGames();
}

/// The games of a player on one of the sites.
final class GamesOfPlayer extends GameGroup {
  const GamesOfPlayer(this.site, this.name);

  final GameSite site;

  /// The sites do not mind upper case, and neither does [==].
  final String name;

  /// The side that the player had in a game, or null if it is not one of theirs.
  Side? sideIn(GameRow row) {
    if (!(row.link?.startsWith(site.address) ?? false)) return null;
    final wanted = name.toLowerCase();
    if (row.white?.toLowerCase() == wanted) return Side.white;
    if (row.black?.toLowerCase() == wanted) return Side.black;
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is GamesOfPlayer &&
      other.site == site &&
      other.name.toLowerCase() == name.toLowerCase();

  @override
  int get hashCode => Object.hash(site, name.toLowerCase());
}

/// The games of none of the players that are known: from files, or against the computer.
final class OtherGames extends GameGroup {
  const OtherGames();
}

/// The [side] is that of the person whom the group is about, if it is known.
typedef GroupedGame = ({GameRow row, Side? side});

/// The players that the user has added.
final knownPlayersProvider = Provider<List<GamesOfPlayer>>((ref) {
  final sites = GameSite.values.asNameMap();
  return [
    for (final player in ref.watch(playersProvider))
      if (sites[player.site] case final site?) GamesOfPlayer(site, player.name),
  ];
});

/// The games of a group, the newest first.
final groupedGamesProvider = Provider.autoDispose.family<List<GroupedGame>, GameGroup>((
  ref,
  group,
) {
  final rows = ref.watch(gameLibraryProvider);
  switch (group) {
    case UserGames():
      return [
        for (final row in rows)
          if (row.userSide case final side?) (row: row, side: side),
      ];
    case GamesOfPlayer():
      return [
        for (final row in rows)
          if (group.sideIn(row) case final side?) (row: row, side: side),
      ];
    case OtherGames():
      final players = ref.watch(knownPlayersProvider);
      return [
        for (final row in rows)
          if (groupOf(row, players) is OtherGames) (row: row, side: row.userSide),
      ];
  }
});

/// The first of the [players] who played a game, or the other games.
GameGroup groupOf(GameRow row, List<GamesOfPlayer> players) =>
    players.where((player) => player.sideIn(row) != null).firstOrNull ?? const OtherGames();
