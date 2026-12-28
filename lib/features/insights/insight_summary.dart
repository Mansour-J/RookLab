import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/features/insights/insight_filters.dart';
import 'package:rooklab/features/insights/insight_rows.dart';
import 'package:rooklab/features/insights/insights_overview.dart';
import 'package:rooklab/features/insights/insights_scope.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';

/// The most important things that the games of a player say, for the page about that player.
class InsightSummary extends ConsumerWidget {
  const InsightSummary(
    this.group, {
    super.key,
    required this.path,
    required this.count,
    required this.onAnalyse,
  });

  final GameGroup group;

  /// Where the page about the player is.
  final String path;

  /// How many more games [onAnalyse] would analyse.
  final int count;

  final VoidCallback onAnalyse;

  /// How many things there are to read of each kind. The rest is on a page of its own.
  static const _maxRows = 2;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final InsightsState(:games, :done, :total, :isComplete) = ref.watch(
      insightGamesProvider(group),
    );
    final insights = ref.watch(insightsProvider(group));
    final waiting = ref.watch(gameAnalyserProvider.select((it) => it.waiting.length));
    final stranger = group.strangerIn(ref);
    final hasEnough = games.length >= Insights.minGames;
    return InsightsScope(
      group: group,
      path: '$path/about',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const InsightFilters(),
          SectionTitle(
            group.titleIn(l10n, ref),
            explanation: hasEnough && stranger != null ? l10n.youMeans(stranger) : null,
          ),
          if (analysisProblemIn(l10n, ref) case final problem?)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Notice.warning(problem),
            ),
          if (!isComplete)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.readingYourGames(done, total), style: faint),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(value: done / total),
                ],
              ),
            )
          else if (!hasEnough)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: LinearProgressIndicator(value: games.length / Insights.minGames),
                    ),
                  ),
                  Text(l10n.insightsProgress(games.length, Insights.minGames), style: faint),
                  const SizedBox(height: 10),
                  if (waiting > 0)
                    Text(l10n.analysingGames(waiting))
                  else if (count > 0)
                    FilledButton.icon(
                      onPressed: onAnalyse,
                      icon: const Icon(Icons.query_stats),
                      label: Text(l10n.analyseSomeGames(count)),
                    ),
                ],
              ),
            )
          else if (!insights.hasEnough)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text('${l10n.gameCount(insights.games.length)}. ${l10n.insightsNothingLeft}'),
            )
          else ...[
            const InsightsOverview(maxRows: _maxRows),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
              child: Wrap(
                children: [
                  TextButton.icon(
                    onPressed: () => context.go('$path/insights'),
                    icon: const Icon(Icons.insights),
                    label: Text(l10n.seeAllInsights),
                  ),
                  if (waiting > 0)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(l10n.analysingGames(waiting), style: faint),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
