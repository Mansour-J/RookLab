import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/insights/topic_words.dart';
import 'package:rooklab/features/insights/topic_work.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';

/// What costs the player the most, with a button for what helps against it. Can stand on any page. Takes no room if
/// the games of the [group] say nothing like that, or not yet.
class MainFinding extends ConsumerWidget {
  const MainFinding(this.group, {super.key, required this.path, this.isAboutAll = false});

  final GameGroup group;

  /// Where the pages of the topics are. That about the finding has the games.
  final String path;

  /// Whether all games count, for a page that does not show the filter.
  final bool isAboutAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final insights = ref.watch(isAboutAll ? allInsightsProvider(group) : insightsProvider(group));
    final finding = insights.mainFinding;
    if (finding == null) return const SizedBox();
    final l10n = AppLocalizations.of(context);
    final work = workOn(context, ref, insights: insights, finding: finding);
    void seeGames() => context.go('$path/${finding.id}');
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final onCard = colors.onPrimaryContainer;
    return Material(
      color: colors.primaryContainer,
      borderRadius: AppTheme.cardRadius,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          // Beside a card that is higher, the button is at the bottom.
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.workOnThis, style: theme.textTheme.labelLarge?.copyWith(color: onCard)),
                  const SizedBox(height: 4),
                  Text(
                    finding.titleIn(l10n, insights),
                    style: theme.textTheme.titleLarge?.copyWith(color: onCard, fontSize: 20),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    finding.aboutIn(l10n, insights),
                    style: theme.textTheme.bodyMedium?.copyWith(color: onCard),
                  ),
                  if (work == null || !finding.isAdviceOnButton) ...[
                    const SizedBox(height: 8),
                    Text(
                      finding.advice(l10n),
                      style: theme.textTheme.bodyMedium?.copyWith(color: onCard),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Wrap(
                spacing: 4,
                runSpacing: 8,
                children: [
                  if (work case (:final label, :final start)?) ...[
                    FilledButton(onPressed: start, child: Text(label)),
                    TextButton(
                      onPressed: seeGames,
                      style: TextButton.styleFrom(foregroundColor: onCard),
                      child: Text(l10n.seeGames),
                    ),
                  ] else
                    FilledButton(onPressed: seeGames, child: Text(l10n.seeGames)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
