import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_panel.dart';
import 'package:rooklab/features/board/game_status_text.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// A board for playing through moves, for both sides.
class BoardScreen extends ConsumerWidget {
  const BoardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final BoardState(:game, :orientation) = ref.watch(boardControllerProvider);
    final isCompact = WindowSize.of(context) == WindowSize.compact;

    return Scaffold(
      appBar: isCompact ? AppBar(title: Text(l10n.destinationBoard)) : null,
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(isCompact ? 8 : 24),
          child: BoardLayout(
            board: BoardView(
              position: game.position,
              lastMove: game.moves.lastOrNull?.onBoard,
              orientation: orientation,
              semanticLabel: l10n.boardDescription(game.status.headline(l10n)),
              onMove: game.status is GameOngoing
                  ? ref.read(boardControllerProvider.notifier).play
                  : null,
            ),
            panel: const BoardPanel(),
          ),
        ),
      ),
    );
  }
}
