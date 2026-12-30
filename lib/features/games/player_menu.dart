import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/games/claim_player.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/player_table.dart';

/// What can be done with a player in the list.
class PlayerMenu extends ConsumerWidget {
  const PlayerMenu(this.row, this.group, {super.key});

  final PlayerRow row;
  final GamesOfPlayer group;

  void _remove(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final restore = ref.read(playersProvider.notifier).delete(row);
    final count = ref.read(countProvider);
    count(Event.itemRemove(Item.player));
    showWithUndo(
      context,
      l10n.playerRemoved(row.name),
      label: l10n.undo,
      onUndo: () {
        restore();
        count(Event.changeUndo(Item.player));
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return MenuAnchor(
      menuChildren: [
        AsButton(
          child: CheckboxMenuButton(
            value: row.isUser,
            onChanged: (isUser) {
              ref.read(claimPlayerProvider)(group, isUser: isUser ?? false);
              SelectionFeedback.give(context);
            },
            child: Text(l10n.thisIsMe),
          ),
        ),
        AsButton(
          child: MenuItemButton(
            onPressed: () => _remove(context, ref),
            leadingIcon: const Icon(Icons.close),
            child: Text(l10n.forgetPlayer(row.name)),
          ),
        ),
      ],
      builder: (context, menu, _) => IconButton(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        tooltip: '${l10n.moreActions}: ${row.name}',
        icon: const Icon(Icons.more_vert),
      ),
    );
  }
}
