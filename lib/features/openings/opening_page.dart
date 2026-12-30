import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/openings/opening_board.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/notation/position_words.dart';

/// A board on which the user goes through openings, and what there is to say about the position beside or below it.
class OpeningPage extends ConsumerWidget {
  const OpeningPage(
    this.board, {
    super.key,
    required this.header,
    required this.controls,
    required this.moves,
  });

  final NotifierProvider<OpeningBoard, OpeningBoardState> board;
  final Widget header;
  final Widget controls;

  /// Scrolls.
  final Widget moves;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final (:game, :orientation) = ref.watch(board);
    final controller = ref.read(board.notifier);
    final steps = controller.stepsIn(game);
    final Size(:width, :shortestSide) = MediaQuery.sizeOf(context);
    final fillsWidth = WindowSize.forWidth(width) == WindowSize.compact;
    return PageShortcuts(
      keys: [
        ...steps.keys(l10n),
        PageKey(const [Keys.flip], l10n.flipBoard, controller.flip),
      ],
      child: Scaffold(
        body: SafeArea(
          child: Padding(
            padding: switch (WindowSize.forWidth(shortestSide)) {
              _ when fillsWidth => EdgeInsets.zero,
              WindowSize.compact => const EdgeInsets.all(8),
              _ => const EdgeInsets.all(24),
            },
            child: BoardLayout(
              header: header,
              board: BoardView(
                position: game.position,
                lastMove: game.moves.lastOrNull?.onBoard,
                orientation: orientation,
                borderRadius: BorderRadius.circular(fillsWidth ? 0 : 4),
                semanticLabel: l10n.boardDescription(
                  game.status.headline(l10n),
                  game.position.board.inWords(l10n),
                ),
                onMove: game.status is GameOngoing ? controller.play : null,
                onStep: steps.step,
              ),
              controls: controls,
              moves: moves,
              minMovesHeight: 180,
            ),
          ),
        ),
      ),
    );
  }
}
