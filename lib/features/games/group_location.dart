import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/storage/game_table.dart';

/// The page about the games of a group.
String groupLocation(GameGroup group) => switch (group) {
  GamesOfPlayer(:final site, :final name) =>
    '/games/players/${site.name}/${Uri.encodeComponent(name)}',
  GamesOfPerson(:final id) => '/games/people/${Uri.encodeComponent(id)}',
  OtherGames() => '/games/other',
  UserGames() => '/games/insights',
};

/// What there is to see about a group. Each is a tab with an address of its own, below that of the group.
enum PlayerTab {
  games(''),
  insights('/insights'),
  openings('/plays'),
  ratings('/ratings');

  const PlayerTab(this._path);

  final String _path;

  /// What comes behind the address of the page about [group]. The page about the user starts with what the games say,
  /// because that is what leads there.
  String pathFor(GameGroup group) => switch (this) {
    insights when group is UserGames => '',
    games when group is UserGames => '/games',
    _ => _path,
  };
}

/// The report on a game, from which going back leads to the page at [from].
String gameLocation(String id, {String from = '/games'}) =>
    from == '/games' ? '$from/$id' : '$from/game/$id';

/// Finds the report on a game so that going back leads to the player whose game it is.
final gameLocationProvider = Provider<String Function(String id)>(
  (ref) => (id) {
    final row = ref.read(gameLibraryProvider.notifier).row(id);
    if (row == null) return gameLocation(id);
    return gameLocation(id, from: groupLocation(ref.read(ownerProvider)(row)));
  },
);

/// The first person or player who played a game, or the other games.
final ownerProvider = Provider<GameGroup Function(GameRow row)>(
  (ref) =>
      (row) => switch (groupOf(row, ref.read(knownPlayersProvider))) {
        final GamesOfPlayer player => ref.read(wholePersonProvider(player)),
        final others => others,
      },
);
