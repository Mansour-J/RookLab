import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/board/board_command.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Stands where the moves of the game will be.
class NoMoves extends ConsumerWidget {
  const NoMoves({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 4),
        child: Column(
          children: [
            Text(
              l10n.noMovesYet,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            TextButton.icon(
              onPressed: () => BoardCommand.load.run(context, ref),
              icon: Icon(BoardCommand.load.icon),
              label: Text(BoardCommand.load.label(l10n)),
            ),
          ],
        ),
      ),
    );
  }
}
