import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/board/board_command.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Lists the keys that work on the Board screen. Some of them do things that have no button.
Future<void> showShortcutsDialog(BuildContext context) =>
    showDialog(context: context, builder: (context) => const _ShortcutsDialog());

class _ShortcutsDialog extends StatelessWidget {
  const _ShortcutsDialog();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.keyboardShortcuts),
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: Column(
          children: [
            for (final command in BoardCommand.values)
              if (command.keyNames(theme.platform) case final keys?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: MergeSemantics(
                    child: Row(
                      children: [
                        Expanded(child: Text(command.label(l10n))),
                        const SizedBox(width: 16),
                        Text(
                          keys,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close))],
    );
  }
}
