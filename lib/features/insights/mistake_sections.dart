import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/features/insights/insight_rows.dart';
import 'package:rooklab/features/insights/insights_scope.dart';
import 'package:rooklab/features/insights/topic_words.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/missed_chance.dart';
import 'package:rooklab/insights/mistake_cause.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Why moves were mistakes, the most frequent reason first.
List<Widget> whyMistakes(AppLocalizations l10n, Insights insights) => insights.mistakes == 0
    ? [Padding(padding: const EdgeInsets.only(top: 16), child: Text(l10n.noMistakesFound))]
    : _counts(insights, l10n.whyMistakes, MistakeCause.values, (cause) => cause.label(l10n));

/// What the mistakes and the missed chances were made of.
List<Widget> moreAboutMistakes(AppLocalizations l10n, Insights insights) {
  final ideas = [
    for (final idea in Idea.values)
      if (IdeaUse.values.any((use) => insights.of(IdeaTopic(idea, use)).isNotEmpty)) idea,
  ];
  return [
    ..._counts(insights, l10n.whereItHit, Blow.values, (blow) => blow.label(l10n)),
    ..._counts(insights, l10n.whatYouMissed, ChanceKind.values, (kind) => kind.label(l10n)),
    if (ideas.isNotEmpty) ...[
      SectionTitle(l10n.ideasTitle, explanation: l10n.explainIdeas),
      SectionCard([for (final idea in ideas) _IdeaRow(idea, insights)]),
    ],
  ];
}

List<Widget> _counts<T extends Topic>(
  Insights insights,
  String title,
  List<T> topics,
  String Function(T topic) labelOf,
) {
  final counts = [
    for (final topic in topics)
      if (insights.of(topic).length case final count when count > 0) (topic: topic, count: count),
  ]..sort((a, b) => b.count.compareTo(a.count));
  return [
    if (counts.isNotEmpty) ...[
      SectionTitle(title),
      SectionCard([
        for (final (:topic, :count) in counts)
          CountRow(labelOf(topic), count: count, most: counts.first.count, topic: topic),
      ]),
    ],
  ];
}

/// How well the user knows an idea, and the games in which it came up.
class _IdeaRow extends StatelessWidget {
  const _IdeaRow(this.idea, this.insights);

  final Idea idea;
  final Insights insights;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final level = insights.levelOf(idea);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          MergeSemantics(
            child: SizedBox(
              width: 200,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(idea.label(l10n), style: theme.textTheme.bodyLarge),
                  Text(
                    level.label(l10n),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: switch (level) {
                        IdeaLevel.mastered => colors.goodMove,
                        IdeaLevel.learning => colors.inaccuracy,
                        IdeaLevel.needsWork => colors.mistake,
                        IdeaLevel.unknown => colors.onSurfaceVariant,
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          Wrap(
            children: [
              for (final use in IdeaUse.values)
                TextButton(
                  onPressed: insights.of(IdeaTopic(idea, use)).isEmpty
                      ? null
                      : () =>
                            context.go(InsightsScope.of(context).locationOf(IdeaTopic(idea, use))),
                  child: Text('${use.label(l10n)} ${insights.of(IdeaTopic(idea, use)).length}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
