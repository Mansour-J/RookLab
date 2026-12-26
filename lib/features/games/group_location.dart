import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';

/// The page about the games of a group.
String groupLocation(GameGroup group) => switch (group) {
  GamesOfPlayer(:final site, :final name) =>
    '/games/players/${site.name}/${Uri.encodeComponent(name)}',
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
    return gameLocation(id, from: groupLocation(groupOf(row, ref.read(knownPlayersProvider))));
  },
);
