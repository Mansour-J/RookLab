import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/studies/studies.dart';

/// Something that could become a study. A note belongs into the comments of the [game].
typedef NewStudy = ({String name, Game game, Side side});

/// Asks the user for a name and a folder, and keeps them. Returns their identifiers, and none if the user does not want to.
///
/// The app shows a dialog for that. Without one, they go to the inbox at once.
final askToKeepProvider = Provider<Future<List<String>> Function(List<NewStudy> studies)>(
  (ref) =>
      (studies) async => ref.read(studiesProvider.notifier).addAll(studies),
);

/// The same for somebody who only wants to know whether they are kept.
final keepStudiesProvider = Provider<Future<bool> Function(List<NewStudy> studies)>(
  (ref) =>
      (studies) async => (await ref.read(askToKeepProvider)(studies)).isNotEmpty,
);
