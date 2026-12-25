import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';

/// Keeps a game, and shows a report on it. Most features do not know who does that. The app says.
final analyseGameProvider = Provider<void Function(Game game)>(
  (ref) => throw StateError('analyseGameProvider has no value until the app overrides it.'),
);
