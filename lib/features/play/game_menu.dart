import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/side_tile.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/features/play/bot_match.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/player_names.dart';
import 'package:rooklab/features/play/turning.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/setting.dart';

// What the menu of a game offers when nobody in particular is the user.

/// What turns after a move, when two people play.
List<Widget> turningItems(BuildContext context, WidgetRef ref) {
  final l10n = AppLocalizations.of(context);
  return _choice(context, ref, turningProvider, l10n.whatTurns, {
    for (final turning in Turning.values) turning: turning.inWords(l10n),
  });
}

/// How fast two bots play, and whether there is a bar.
List<Widget> matchItems(BuildContext context, WidgetRef ref) {
  final l10n = AppLocalizations.of(context);
  final hasBar = ref.watch(matchBarProvider);
  return [
    ..._choice(context, ref, matchSpeedProvider, l10n.matchSpeed, {
      for (final speed in MatchSpeed.values) speed: speed.inWords(l10n),
    }),
    AsButton(
      isSelected: hasBar,
      child: MenuItemButton(
        leadingIcon: Icon(hasBar ? Icons.check_box : Icons.check_box_outline_blank),
        onPressed: () => unawaited(ref.read(matchBarProvider.notifier).select(!hasBar)),
        child: Text(l10n.evaluationBar),
      ),
    ),
  ];
}

List<Widget> _choice<T>(
  BuildContext context,
  WidgetRef ref,
  SettingProvider<T> setting,
  String title,
  Map<T, String> choices,
) {
  final theme = Theme.of(context);
  final selected = ref.watch(setting);
  return [
    Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Text(
        title,
        style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    ),
    for (final MapEntry(key: value, value: name) in choices.entries)
      AsButton(
        isSelected: value == selected,
        child: MenuItemButton(
          leadingIcon: Icon(
            value == selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
          ),
          onPressed: () => unawaited(ref.read(setting.notifier).select(value)),
          child: Text(name),
        ),
      ),
    const Divider(height: 8),
  ];
}

/// Asks two people which of them gives up. Null if neither does.
Future<Side?> askWhoResigns(BuildContext context, GameSetup setup) => showDialog<Side>(
  context: context,
  builder: (context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.whoResigns),
      contentPadding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
      content: Column(
        children: [
          for (final side in Side.values)
            ListTile(
              leading: SideTile(side: side),
              title: Text(
                setup.nameOf(side, l10n),
                semanticsLabel: spokenName(setup.nameOf(side, l10n), side, l10n),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => Navigator.pop(context, side),
            ),
        ],
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.keepPlaying))],
    );
  },
);
