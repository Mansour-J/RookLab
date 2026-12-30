import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/insights/insight_rows.dart';
import 'package:rooklab/features/insights/insights_scope.dart';
import 'package:rooklab/features/insights/topic_words.dart';
import 'package:rooklab/features/insights/topic_work.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// What is worth knowing about the games, the most important first.
class InsightsOverview extends ConsumerWidget {
  const InsightsOverview({super.key, this.maxRows});

  /// How many there may be of each kind, if it is to be short.
  final int? maxRows;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insights = ref.watch(insightsProvider(InsightsScope.of(context).group));
    final Insights(:findings, :mainFinding, :strengths, :record, :accuracy) = insights;
    final others = _some(findings.where((finding) => finding != mainFinding));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Text(
            [
              l10n.gameCount(record.games),
              l10n.scoredPercent(percent(record.score, 1)),
              if (accuracy != null) '${l10n.accuracy} ${l10n.accuracyOf('${accuracy.round()}')}',
            ].join(' · '),
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
        ),
        TwoColumns(
          left: [
            if (mainFinding != null) _MainFinding(mainFinding, insights),
            if (findings.isEmpty)
              Padding(padding: const EdgeInsets.all(16), child: Text(l10n.noFindings)),
          ],
          right: [
            if (others.isNotEmpty) SectionTitle(l10n.alsoWorthALook),
            for (final finding in others)
              FindingRow(
                icon: finding.icon,
                color: colors.mistake,
                title: finding.titleIn(l10n, insights),
                text: finding.aboutIn(l10n, insights),
                topic: finding,
              ),
            if (strengths.isNotEmpty) SectionTitle(l10n.whatYouDoWell),
            for (final strength in _some(strengths))
              FindingRow(
                icon: strength.icon,
                color: colors.goodMove,
                title: strength.label(l10n),
                text: strength.aboutIn(l10n, insights),
                topic: strength,
              ),
          ],
        ),
      ],
    );
  }

  List<T> _some<T>(Iterable<T> all) => (maxRows == null ? all : all.take(maxRows!)).toList();
}

/// What costs the user the most, and what to do about it.
class _MainFinding extends ConsumerWidget {
  const _MainFinding(this.finding, this.insights);

  final Finding finding;
  final Insights insights;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final scope = InsightsScope.of(context);
    final work = workOn(context, ref, group: scope.group, finding: finding);
    void seeGames() => context.go(scope.locationOf(finding));
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final onCard = colors.onPrimaryContainer;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Material(
        color: colors.primaryContainer,
        borderRadius: AppTheme.cardRadius,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(finding.icon, size: 20, color: onCard),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.workOnThis,
                            style: theme.textTheme.labelLarge?.copyWith(color: onCard),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      finding.titleIn(l10n, insights),
                      style: theme.textTheme.titleLarge?.copyWith(color: onCard),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      finding.aboutIn(l10n, insights),
                      style: theme.textTheme.bodyLarge?.copyWith(color: onCard),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      finding.advice(l10n),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: onCard,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (work case (:final icon, :final label, :final start)?) ...[
                    FilledButton.icon(onPressed: start, icon: Icon(icon), label: Text(label)),
                    TextButton(
                      onPressed: seeGames,
                      style: TextButton.styleFrom(foregroundColor: onCard),
                      child: Text(l10n.seeGames),
                    ),
                  ] else
                    FilledButton(onPressed: seeGames, child: Text(l10n.seeGames)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
