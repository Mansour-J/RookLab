import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/storage/saved_text.dart';

/// Where the game on the board is kept while the app is closed.
///
/// Overridden in `loadApp`, because it has to be read before the first frame.
final savedBoardProvider = Provider<SavedText>(
  (ref) => throw StateError('savedBoardProvider has no value until loadApp() overrides it.'),
);

/// What is kept of the Board screen. The history of changes is not. The [study] is the one that the game belongs to.
typedef SavedBoard = ({Game game, Side orientation, String? study});

String writeBoard(SavedBoard board) => jsonEncode({
  'version': 1,
  'game': writePgn(board.game),
  // PGN has no way to say at which move a game is opened.
  'path': board.game.path,
  'orientation': board.orientation.name,
  'study': ?board.study,
});

/// Understands what [writeBoard] writes. Throws a [FormatException] or a [GameTextException] for
/// anything else.
SavedBoard readBoard(String text) => switch (jsonDecode(text)) {
  {
        'version': 1,
        'game': final String game,
        'path': final List<Object?> path,
        'orientation': final String orientation,
      } &&
      final Map<String, Object?> board =>
    (
      game: readGame(game).game.goAlong(path.whereType<int>()),
      orientation: orientation == Side.black.name ? Side.black : Side.white,
      study: switch (board['study']) {
        final String study => study,
        _ => null,
      },
    ),
  _ => throw FormatException('Not a saved board', text),
};
