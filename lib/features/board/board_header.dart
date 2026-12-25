import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chessboard/side_tile.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/features/board/board_command.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/game_status_text.dart';
import 'package:rooklab/features/board/move_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// The state of the game, and what can be done with it as a whole.
class BoardHeader extends ConsumerWidget {
  const BoardHeader({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final game = ref.watch(boardControllerProvider.select((state) => state.game));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
      child: Row(
        children: [
          Expanded(child: _Status(game: game)),
          const BoardCommandButton(BoardCommand.undo),
          const BoardCommandButton(BoardCommand.redo),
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
    final platform = Theme.of(context).platform;

    Widget item(BoardCommand command) => MenuItemButton(
      onPressed: command.isPossible(state) ? () => command.run(context, ref) : null,
      leadingIcon: Icon(command.icon),
      shortcut: context.hasMouse ? command.keysOn(platform).firstOrNull : null,
      child: Text(command.label(l10n)),
    );

    return MenuAnchor(
      menuChildren: [
        item(BoardCommand.newGame),
        item(BoardCommand.load),
        const Divider(),
        item(BoardCommand.copyGame),
        item(BoardCommand.copyPosition),
        const Divider(),
        item(BoardCommand.makeMainLine),
        item(BoardCommand.delete),
        if (context.hasMouse) ...[const Divider(), item(BoardCommand.showKeys)],
      ],
      builder: (context, menu, _) => IconButton(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        tooltip: l10n.moreActions,
        icon: const Icon(Icons.more_vert),
      ),
    );
  }
}
