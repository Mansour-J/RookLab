import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/training/own_puzzle_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';

/// Leads from the Training screen to the puzzles from analysed games, and says how many are waiting.
class OwnPuzzlesEntry extends ConsumerWidget {
  const OwnPuzzlesEntry({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    // Only those that a player on the next page has.
    final puzzles = [for (final player in ref.watch(puzzlePlayersProvider)) ...player.puzzles];
    final isWaiting = puzzles.having(PuzzleStatus.ready).isNotEmpty;
    return AsButton(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        child: Material(
          color: colors.surfaceContainerLow,
          borderRadius: AppTheme.cardRadius,
          child: InkWell(
            borderRadius: AppTheme.cardRadius,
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
                          l10n.ownPuzzlesIntro,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        if (puzzles.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            puzzles.statusInWords(l10n),
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: isWaiting ? colors.primary : colors.onSurfaceVariant,
                              fontWeight: isWaiting ? FontWeight.w700 : null,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right, color: colors.onSurfaceVariant),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
