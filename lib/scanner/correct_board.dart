import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';

/// What the user says is on a board: a legal position, and the side at the bottom.
typedef CorrectedBoard = ({Position position, Side bottom});

/// How many squares have something else on them than what was [found] there.
int correctionsOf(FoundBoard found, CorrectedBoard corrected) {
  final before = (found.bottom == corrected.bottom ? found : found.turned()).board;
  final after = corrected.position.board;
  return Square.values.where((it) => before.pieceAt(it) != after.pieceAt(it)).length;
}

/// Shows a [picture] with a board that was found in it, and lets the user correct the position. Null if they leave it as
/// it is. Overridden in `app/connections.dart`.
typedef CorrectBoard = Future<CorrectedBoard?> Function(Picture picture, FoundBoard found);

final correctBoardProvider = Provider<CorrectBoard>(
  (ref) => throw StateError('correctBoardProvider has no value until the app overrides it.'),
);
