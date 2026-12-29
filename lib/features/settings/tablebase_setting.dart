import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/engine/tablebases.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/places.dart';

/// Where the tablebases are, and what is in that folder.
class TablebaseSetting extends ConsumerWidget {
  const TablebaseSetting({super.key});

  Future<void> _choose(WidgetRef ref) async {
    final setting = ref.read(tablebaseFolderProvider.notifier);
    final folder = await ref.read(chooseFolderProvider)();
    if (folder != null) await setting.select(folder);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final folder = ref.watch(tablebaseFolderProvider);
    if (folder == null) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          onPressed: () => unawaited(_choose(ref)),
          icon: const Icon(Icons.folder_open),
          label: Text(l10n.chooseFolder),
        ),
      );
    }
    final found = ref.watch(tablebasesProvider);
    final tablebases = found.isLoading ? null : found.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChosenPlace(
          icon: Icons.folder_outlined,
          title: switch (tablebases) {
            UsableTablebases(:final count, :final pieces) => l10n.tablebasesFound(count, pieces),
            _ => null,
          },
          path: folder,
        ),
        if (tablebases case UnusableTablebases(:final problem, :final file))
          Notice.error(switch (problem) {
            TablebaseProblem.gone => l10n.tablebasesGone,
            TablebaseProblem.empty => l10n.tablebasesEmpty,
            TablebaseProblem.damaged => l10n.tablebasesDamaged(file!),
            TablebaseProblem.name => l10n.tablebasesBadName,
          }),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            OutlinedButton(
              onPressed: () => unawaited(_choose(ref)),
              child: Text(l10n.chooseOtherFolder),
            ),
            if (tablebases is UnusableTablebases)
              TextButton(
                onPressed: () => ref.invalidate(tablebasesProvider),
                child: Text(l10n.checkAgain),
              ),
            TextButton(
              onPressed: () => unawaited(ref.read(tablebaseFolderProvider.notifier).select(null)),
              child: Text(l10n.remove),
            ),
          ],
        ),
      ],
    );
  }
}

/// Something on this computer that the user has chosen.
class ChosenPlace extends StatelessWidget {
  const ChosenPlace({super.key, required this.icon, required this.title, required this.path});

  final IconData icon;

  /// Null as long as it is not known.
  final String? title;

  final String path;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Row(
        children: [
          Icon(icon, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title case final title?) Text(title, style: theme.textTheme.bodyLarge),
                Text(
                  path,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
