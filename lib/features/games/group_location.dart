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
