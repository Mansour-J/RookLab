import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_progress.dart';
import 'package:rooklab/downloads/download_tile.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';

/// Where all puzzles come from, unless something else is chosen for them.
class UsualCollection extends ConsumerWidget {
  const UsualCollection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PuzzleCollections(
    selected: ref.watch(usedCollectionProvider),
    onSelected: (collection) =>
        unawaited(ref.read(puzzleCollectionProvider.notifier).select(collection)),
  );
}

/// A choice between the collections of puzzles that are there, and a way to have more.
class PuzzleCollections extends ConsumerWidget {
  const PuzzleCollections({super.key, required this.selected, required this.onSelected});

  /// Null for the one that comes with the app.
  final Download? selected;

  /// Also called with a collection that has only begun to arrive.
  final ValueChanged<Download?> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final faint = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final count = ref.watch(puzzlesProvider).value?.length;
    return RadioGroup<Download?>(
      groupValue: selected,
      onChanged: onSelected,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Choice(
            value: null,
            isPossible: true,
            onTap: () => onSelected(null),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.collectionOfApp, style: Theme.of(context).textTheme.bodyLarge),
                if (count != null) Text(l10n.collectionSource(count), style: faint),
              ],
            ),
          ),
          for (final collection in Download.of(DownloadGroup.puzzles))
            if (ref.watch(downloadsProvider)[collection] is! BuiltIn)
              Row(
                children: [
                  Expanded(
                    child: _Choice(
                      value: collection,
                      isPossible: ref.watch(isReadyProvider(collection)),
                      onTap: () => onSelected(collection),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(collection.name, style: Theme.of(context).textTheme.bodyLarge),
                          DownloadProgress(collection),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  DownloadButton(
                    collection,
                    // Whoever gets their first collection wants to use it. Until it is there, the
                    // puzzles of the app do.
                    onStart: selected == null ? () => onSelected(collection) : null,
                  ),
                ],
              ),
        ],
      ),
    );
  }
}

/// A choice that can be tapped anywhere.
class _Choice extends StatelessWidget {
  const _Choice({
    required this.value,
    required this.isPossible,
    required this.onTap,
    required this.child,
  });

  final Download? value;
  final bool isPossible;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: InkWell(
      onTap: isPossible ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Radio<Download?>(value: value, enabled: isPossible),
            const SizedBox(width: 8),
            Expanded(child: child),
          ],
        ),
      ),
    ),
  );
}
