import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/features/play/bot_match.dart';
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

/// How fast two bots play.
List<Widget> speedItems(BuildContext context, WidgetRef ref) {
  final l10n = AppLocalizations.of(context);
  return _choice(context, ref, matchSpeedProvider, l10n.matchSpeed, {
    for (final speed in MatchSpeed.values) speed: speed.inWords(l10n),
  });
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
Future<Side?> askWhoResigns(BuildContext context) => showDialog<Side>(
  context: context,
  builder: (context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.whoResigns),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.keepPlaying)),
        FilledButton(onPressed: () => Navigator.pop(context, Side.white), child: Text(l10n.white)),
        FilledButton(onPressed: () => Navigator.pop(context, Side.black), child: Text(l10n.black)),
      ],
    );
  },
);
