import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/figurines.dart';

/// Asks whether the game should go on from the earlier position that the user looks at.
Future<bool> askToPlayOn(BuildContext context, PlayState state) async {
  final next = state.line.moves[state.game.moves.length];
  final isSure = await showDialog<bool>(
    context: context,
    builder: (context) {
      final l10n = AppLocalizations.of(context);
      return AlertDialog(
        title: Text(l10n.playOnQuestion),
        scrollable: true,
        content: Text(
          [
            l10n.playOnLoses(next.numberedFigurine),
            if (state.times.isNotEmpty) l10n.clocksGoBack,
          ].join(' '),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l10n.cancel)),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.playOnFromHere),
          ),
        ],
      );
    },
  );
  return isSure ?? false;
}
