import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';

/// Finds the boards in a picture, in the order in which one reads them: from the top to the bottom, and from left to
/// right. Empty if there are none. It works away from the screen. Tests replace it.
typedef FindBoards = Future<List<FoundBoard>> Function(Picture picture);

/// There are no eyes yet. See `docs/scanner-plan.md`.
final findBoardsProvider = Provider<FindBoards>(
  (ref) =>
      (picture) async => const [],
);
