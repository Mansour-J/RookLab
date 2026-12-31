import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/training/own_games_words.dart';
import 'package:rooklab/features/training/own_puzzle_words.dart';
import 'package:rooklab/features/training/puzzle_search.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/training/training.dart';

/// Everyone with analysed games, whose puzzles can be opened.
class OwnPuzzlesScreen extends ConsumerWidget {
  const OwnPuzzlesScreen({super.key, required this.iconOf, required this.whoAreYou});

  /// The picture of a player. The training does not know the feature that has it.
  final Widget Function(GamesOfPlayer player) iconOf;

  /// Finds out whose games are those of the user, which is up to the same feature.
  final Widget whoAreYou;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final players = ref.watch(puzzlePlayersProvider);
    return TrainingPage(
      title: l10n.ownPuzzles,
      onBack: () => context.go(ownGamesLocation),
      backLabel: l10n.back,
      child: players.isEmpty
          ? TrainingMessage(l10n.noAnalysedGames, icon: Icons.lightbulb_outline, action: whoAreYou)
          : ListView(
              padding: const EdgeInsets.fromLTRB(4, 0, 4, 24),
              children: [
                const PuzzleSearch(),
                for (final player in players)
                  _Player(
                    player,
                    icon: switch (player.group) {
                      final GamesOfPlayer group => iconOf(group),
                      _ => const AccentIcon(Icons.folder_outlined, accent: Accent.amber),
                    },
                  ),
              ],
            ),
    );
  }
}

class _Player extends ConsumerWidget {
  const _Player(this.player, {required this.icon});

  final PuzzlePlayer player;
  final Widget icon;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (:group, :games, :puzzles) = player;
    final results = ref.watch(trainingProvider.select((state) => state.ownPuzzles));
    final isWaiting = puzzles.unsolved(results) > 0;
    return AsButton(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: AppTheme.cardRadius,
          onTap: () => context.go(group.puzzleLocation),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                icon,
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(group.title(l10n), style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        [
                          if (group case GamesOfPlayer(:final site)) site.title,
                          l10n.analysedGamesOf(games),
                        ].join(' · '),
                        style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                      ),
                      if (puzzles.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          puzzles.statusInWords(l10n, results),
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
    );
  }
}
