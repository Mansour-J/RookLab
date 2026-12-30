import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/online/online_game.dart';

/// Puts games from a site into the library and analyses them. Returns their identifiers there. The `userName` is
/// that of the user in these games, if it is theirs.
///
/// A month can have a thousand games, so this lets the app draw a frame now and then. It goes on when the user
/// leaves the page in the meantime.
final addGamesProvider =
    Provider<Future<List<String>> Function(List<OnlineGame> games, {String? userName})>(
      (ref) => (games, {userName}) async {
        final library = ref.read(gameLibraryProvider.notifier);
        final ids = <String>[];
        const portion = 10;
        for (var start = 0; start < games.length; start += portion) {
          if (start > 0) await Future<void>.delayed(Duration.zero);
          final readable = <Game>[];
          for (final game in games.skip(start).take(portion)) {
            try {
              readable.add(readGame(game.pgn).game);
            } on GameTextException {
              // Nothing to analyse then, and the others are still worth it.
            }
          }
          final added = library.add(readable, matchLinks: true, userName: userName);
          ids.addAll(added.map((it) => it.id));
        }
        ref.read(gameAnalyserProvider.notifier).analyse([
          for (final id in ids)
            if (!library.row(id)!.isAnalysed) id,
        ]);
        return ids;
      },
    );
