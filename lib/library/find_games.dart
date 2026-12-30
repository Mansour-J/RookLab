import 'package:dartchess/dartchess.dart' show Position;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/played_games.dart';

/// Shows the games of a group in which a position occurred, or all of the library. With [where], only some of them.
typedef FindGames = void Function(
  Position position, {
  GameGroup? group,
  bool Function(PlayedGame game)? where,
});

/// Most features do not know who shows games. The app says.
final findGamesProvider = Provider<FindGames>(
  (ref) => throw StateError('findGamesProvider has no value until the app overrides it.'),
);
