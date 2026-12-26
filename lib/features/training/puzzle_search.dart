import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/own_puzzles/puzzle_finder.dart';

/// Says how far the search for puzzles is, and starts or stops it. Takes no room when there is nothing to
/// search.
class PuzzleSearch extends ConsumerWidget {
  const PuzzleSearch({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final FinderState(:open, :isRunning, :done, :total, :hasFailed) = ref.watch(
      puzzleFinderProvider,
    );
    if (open.isEmpty) return const SizedBox.shrink();
    final finder = ref.read(puzzleFinderProvider.notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 8,
            children: [
              Text(switch (null) {
                _ when isRunning => l10n.searchingGames(done, total),
                _ when hasFailed => l10n.searchFailed,
                _ => l10n.unsearchedGames(open.length),
              }),
              if (isRunning)
                TextButton(onPressed: finder.stop, child: Text(l10n.stopSearching))
              else
                FilledButton.tonal(
                  onPressed: finder.start,
                  child: Text(hasFailed ? l10n.tryAgain : l10n.findPuzzles),
                ),
            ],
          ),
          if (isRunning)
            // The text says it too.
            ExcludeSemantics(child: LinearProgressIndicator(value: done / total)),
        ],
      ),
    );
  }
}
