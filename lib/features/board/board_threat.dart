import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/marks/threat.dart';

/// Whether the best move of the other side is shown on the analysis board.
final showsThreatProvider = Provider.autoDispose<bool>(
  (ref) => ref.watch(markSettingsProvider).at(MarkPlace.analysing).contains(MarkKind.bestMove),
);

/// That move in the position on the board. Nothing is looked for if it is not shown.
final boardThreatProvider = Provider.autoDispose<Threat>((ref) {
  final game = ref.watch(boardControllerProvider.select((state) => state.game));
  return ref.watch(showsThreatProvider) && game.status is GameOngoing
      ? ref.watch(
          threatProvider((
            position: game.position,
            isInFront: true,
            isChess960: game.start.position.castlesAsInChess960,
          )),
        )
      : const Threat();
});
