import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/features/training/own_puzzle_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/training/training.dart';

/// Leads from the Training screen to the puzzles from analysed games, and says how many are waiting.
class OwnPuzzlesEntry extends ConsumerWidget {
  const OwnPuzzlesEntry({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final results = ref.watch(trainingProvider.select((state) => state.ownPuzzles));
    // Only those that a player on the next page has.
    final players = ref.watch(puzzlePlayersProvider);
    final puzzles = [for (final player in players) ...player.puzzles];
    final next = players.where((player) => player.puzzles.unsolved(results) > 0).firstOrNull;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AsButton(
              child: InkWell(
                onTap: () => context.go(ownPuzzlesLocation),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Row(
                    children: [
                      const AccentIcon(Icons.lightbulb_outline, accent: Accent.petrol),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(l10n.ownPuzzles, style: theme.textTheme.titleMedium),
                            const SizedBox(height: 2),
                            Text(
                              puzzles.isEmpty
                                  ? l10n.ownPuzzlesIntro
                                  : puzzles.statusInWords(l10n, results),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
                    ],
                  ),
                ),
              ),
            ),
            if (next != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: FilledButton.tonal(
                    onPressed: () => context.go(
                      next.group.locationOf(
                        next.puzzles.toTrain(results).first,
                        PuzzleLane.training,
                      ),
                    ),
                    child: Text(l10n.trainPublished),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
