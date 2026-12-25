import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_line.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chessboard/side_tile.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/game_status_text.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// The state of the game and what can be done with it.
class BoardPanel extends ConsumerWidget {
  const BoardPanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final line = ref.watch(boardControllerProvider.select((state) => state.line));
    final controller = ref.read(boardControllerProvider.notifier);

    void startNewGame() {
      controller.newGame();
      final isCompact = WindowSize.of(context) == WindowSize.compact;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(l10n.newGameStarted),
            width: isCompact ? null : 400,
            persist: false,
            action: SnackBarAction(label: l10n.undo, onPressed: () => controller.restore(line)),
          ),
        );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatusCard(line: line),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: controller.flip,
                icon: const Icon(Icons.swap_vert),
                label: Text(l10n.flipBoard),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: line.moves.isEmpty ? null : startNewGame,
                icon: const Icon(Icons.restart_alt),
                label: Text(l10n.newGame),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.line});

  final GameLine line;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final GameLine(:status, :moves) = line;
    final detailStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        // Read out whenever it changes, so that a move is confirmed without looking.
        child: Semantics(
          liveRegion: true,
          child: Row(
            children: [
              SideTile(
                side: switch (status) {
                  GameOngoing(:final turn) => turn,
                  GameOver(:final winner) => winner,
                },
              ),
              const SizedBox(width: 16),
              Expanded(
                child: AnimatedSize(
                  duration: Motion.of(context, Motion.quick),
                  alignment: Alignment.topLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(status.headline(l10n), style: theme.textTheme.titleMedium),
                      for (final detail in status.details(l10n)) Text(detail, style: detailStyle),
                      if (moves.isNotEmpty)
                        Text(l10n.lastMove(moves.last.numbered), style: detailStyle),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
