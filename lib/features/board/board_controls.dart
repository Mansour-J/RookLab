import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_shortcut.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Steps through the game, and turns the board around.
class BoardControls extends ConsumerWidget {
  const BoardControls({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(boardControllerProvider.notifier);
    final (isAtStart, isAtEnd) = ref.watch(
      boardControllerProvider.select((state) => (state.game.isAtStart, state.game.isAtEnd)),
    );

    Widget button(BoardShortcut shortcut, String label, IconData icon, VoidCallback? onPressed) =>
        Expanded(
          child: IconButton(
            onPressed: onPressed,
            tooltip: shortcut.describe(context, label),
            icon: Icon(icon),
          ),
        );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          button(
            BoardShortcut.toStart,
            l10n.firstPosition,
            Icons.first_page,
            isAtStart ? null : controller.toStart,
          ),
          button(
            BoardShortcut.back,
            l10n.previousMove,
            Icons.chevron_left,
            isAtStart ? null : controller.back,
          ),
          button(
            BoardShortcut.forward,
            l10n.nextMove,
            Icons.chevron_right,
            isAtEnd ? null : controller.forward,
          ),
          button(
            BoardShortcut.toEnd,
            l10n.lastPosition,
            Icons.last_page,
            isAtEnd ? null : controller.toEnd,
          ),
          button(BoardShortcut.flip, l10n.flipBoard, Icons.swap_vert, controller.flip),
        ],
      ),
    );
  }
}
