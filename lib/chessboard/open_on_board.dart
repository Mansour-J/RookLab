import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';

/// Opens a game on the Board screen, which other features know nothing about. The app says how.
final openOnBoardProvider = Provider<void Function(Game game, Side orientation)>(
  (ref) => throw StateError('openOnBoardProvider has no value until the app overrides it.'),
);

/// The same without leaving the page, for those that have the board beside them.
final putOnBoardProvider = Provider<void Function(Game game, Side orientation)>(
  (ref) => throw StateError('putOnBoardProvider has no value until the app overrides it.'),
);

/// What is on the board now.
final gameOnBoardProvider = Provider<Game>(
  (ref) => throw StateError('gameOnBoardProvider has no value until the app overrides it.'),
);
