import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/studies/studies.dart';

/// Something that could become a study. A note belongs into the comments of the [game].
typedef NewStudy = ({String name, Game game, Side side});

/// Asks the user for a name and a folder, and keeps them. Returns whether it did. The app shows a dialog; until then, and
/// in tests, they go to the inbox without a question.
final keepStudiesProvider = Provider<Future<bool> Function(List<NewStudy> studies)>(
  (ref) => (studies) async {
    for (final (:name, :game, :side) in studies) {
      ref.read(studiesProvider.notifier).add(name: name, game: game, side: side);
    }
    return true;
  },
);
