import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chessboard/side_tile.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_shortcut.dart';
import 'package:rooklab/features/board/game_status_text.dart';
import 'package:rooklab/features/board/move_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// The state of the game, and what can be done with it as a whole.
class BoardHeader extends ConsumerWidget {
  const BoardHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(boardControllerProvider);
    final controller = ref.read(boardControllerProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: [
          Expanded(child: _Status(game: state.game)),
          IconButton(
            onPressed: state.earlier.isEmpty ? null : controller.undo,
            tooltip: BoardShortcut.undo.describe(context, l10n.undo),
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            onPressed: state.later.isEmpty ? null : controller.redo,
            tooltip: BoardShortcut.redo.describe(context, l10n.redo),
            icon: const Icon(Icons.redo),
          ),
          const _Menu(),
        ],
      ),
    );
  }
}

class _Status extends StatelessWidget {
  const _Status({required this.game});

  final Game game;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final Game(:status, :moves) = game;
    final lastMove = moves.lastOrNull;
    final headline = status.headline(l10n);
    final details = status.details(l10n);

    // The move itself already tells about these.
    final toldByMove = lastMove == null ? const <String>{} : {l10n.check, l10n.endingCheckmate};

    return Semantics(
      container: true,
      // Read out whenever it changes, so that a move is confirmed without looking.
      liveRegion: true,
      label: [
        ?lastMove?.inWords(l10n),
        headline,
        for (final (:text, :explanation) in details)
          if (!toldByMove.contains(text)) ...[text, ?explanation],
      ].join('. '),
      excludeSemantics: true,
      child: Row(
        children: [
          SideTile(
            side: switch (status) {
              GameOngoing(:final turn) => turn,
              GameOver(:final winner) => winner,
            },
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(headline, style: theme.textTheme.titleMedium),
                for (final detail in details) _Detail(detail),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Detail extends StatelessWidget {
  const _Detail(this.detail);

  final StatusDetail detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.onSurfaceVariant;
    final text = Text(detail.text, style: theme.textTheme.bodyMedium?.copyWith(color: color));
    final explanation = detail.explanation;
    if (explanation == null) return text;
    return Tooltip(
      message: explanation,
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 6),
      margin: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: text),
          const SizedBox(width: 4),
          Icon(Icons.info_outline, size: 16, color: color),
        ],
      ),
    );
  }
}

/// What is needed less often.
class _Menu extends ConsumerWidget {
  const _Menu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(boardControllerProvider);
    final controller = ref.read(boardControllerProvider.notifier);
    final platform = Theme.of(context).platform;

    MenuItemButton item(
      String label,
      IconData icon,
      VoidCallback? onPressed, {
      BoardShortcut? shortcut,
    }) => MenuItemButton(
      onPressed: onPressed,
      leadingIcon: Icon(icon),
      shortcut: context.hasMouse ? shortcut?.keysOn(platform).first : null,
      child: Text(label),
    );

    return MenuAnchor(
      menuChildren: [
        item(
          l10n.newGame,
          Icons.restart_alt,
          state.isNewGame ? null : controller.newGame,
          shortcut: BoardShortcut.newGame,
        ),
        const Divider(),
        item(
          l10n.makeMainLine,
          Icons.vertical_align_top,
          state.game.isMainLine ? null : controller.makeMainLine,
        ),
        item(
          l10n.deleteMoves,
          Icons.delete_outline,
          state.game.isAtStart ? null : controller.delete,
        ),
      ],
      builder: (context, menu, _) => IconButton(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        tooltip: l10n.moreActions,
        icon: const Icon(Icons.more_vert),
      ),
    );
  }
}
