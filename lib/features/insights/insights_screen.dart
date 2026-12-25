import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/filter_menu.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/insights/insight_rows.dart';
import 'package:rooklab/features/insights/progress_tab.dart';
import 'package:rooklab/features/insights/topic_words.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/insights/missed_chance.dart';
import 'package:rooklab/insights/mistake_cause.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/notation/game_speed_words.dart';

/// What the games of the user have in common: what costs them points, and what they do well.
class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final InsightsState(:games, :done, :total, :isComplete) = ref.watch(insightGamesProvider);
    final hasEnough = games.length >= Insights.minGames;
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => context.go('/games'),
            tooltip: l10n.backToGames,
            icon: const Icon(Icons.arrow_back),
          ),
          title: Text(l10n.insightsTitle),
          bottom: isComplete && hasEnough
              ? TabBar(
                  tabs: [
                    Tab(text: l10n.overviewTab),
                    Tab(text: l10n.mistakes),
                    Tab(text: l10n.progressTitle),
                  ],
                )
              : null,
        ),
        body: !isComplete
            ? _Message(
                icon: Icons.hourglass_top,
                text: l10n.readingYourGames(done, total),
                below: LinearProgressIndicator(value: done / total),
              )
            : hasEnough
            ? const TabBarView(
                children: [
                  _Page(child: _Overview()),
                  _Page(child: _Mistakes()),
                  _Page(child: ProgressTab()),
                ],
              )
            : const _TooFew(),
      ),
    );
  }
}

/// A scrolling column that is not wider than is good to read, with the filter on top.
class _Page extends ConsumerWidget {
  const _Page({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasEnough = ref.watch(insightsProvider.select((insights) => insights.hasEnough));
    final count = ref.watch(insightsProvider.select((insights) => insights.games.length));
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Filters(),
              if (hasEnough)
                child
              else
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('${l10n.gameCount(count)}. ${l10n.insightsNothingLeft}'),
                ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _Filters extends ConsumerWidget {
  const _Filters();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final InsightFilter(:side, :speed, :period) = ref.watch(insightFilterProvider);
    void select(InsightFilter filter) => ref.read(insightFilterProvider.notifier).select(filter);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          FilterMenu<Side>(
            label: l10n.anySide,
            values: {Side.white: l10n.white, Side.black: l10n.black},
            selected: side,
            onSelected: (side) => select(InsightFilter(side: side, speed: speed, period: period)),
          ),
          FilterMenu<GameSpeed>(
            label: l10n.anySpeed,
            values: {for (final speed in GameSpeed.values) speed: speed.label(l10n)},
            selected: speed,
            onSelected: (speed) => select(InsightFilter(side: side, speed: speed, period: period)),
          ),
          FilterMenu<InsightPeriod>(
            label: l10n.allTime,
            values: {
              InsightPeriod.month: l10n.lastMonth,
              InsightPeriod.quarter: l10n.lastQuarter,
              InsightPeriod.year: l10n.lastYear,
            },
            selected: period == InsightPeriod.all ? null : period,
            onSelected: (period) => select(
              InsightFilter(side: side, speed: speed, period: period ?? InsightPeriod.all),
            ),
          ),
        ],
      ),
    );
  }
}

/// Says why there is nothing to see yet, and offers to do something about it.
class _TooFew extends ConsumerWidget {
  const _TooFew();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final InsightsState(:games, :open) = ref.watch(insightGamesProvider);
    final hasUnknown = ref.watch(
      gameLibraryProvider.select((rows) => rows.any((row) => row.userSide == null)),
    );
    final waiting = ref.watch(gameAnalyserProvider.select((it) => it.waiting.length));
    // The latest are first, and a few are enough to begin with.
    final next = open.take(2 * Insights.minGames).toList();
    return _Message(
      icon: Icons.insights,
      text: [
        l10n.insightsNeedGames(games.length, Insights.minGames),
        if (games.length + open.length < Insights.minGames && hasUnknown) l10n.insightsNeedSide,
      ].join('\n\n'),
      below: waiting > 0
          ? Text(l10n.analysingGames(waiting), textAlign: TextAlign.center)
          : next.isNotEmpty
          ? FilledButton.icon(
              onPressed: () => ref.read(gameAnalyserProvider.notifier).analyse(next),
              icon: const Icon(Icons.query_stats),
              label: Text(l10n.analyseSomeGames(next.length)),
            )
          : OutlinedButton.icon(
              onPressed: () => context.go('/games/players'),
              icon: const Icon(Icons.person_search_outlined),
              label: Text(l10n.findPlayer),
            ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, required this.below});

  final IconData icon;
  final String text;
  final Widget below;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              Icon(icon, size: 48, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(text, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 24),
              below,
            ],
          ),
        ),
      ),
    );
  }
}

class _Overview extends ConsumerWidget {
  const _Overview();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final insights = ref.watch(insightsProvider);
    final Insights(:findings, :mainFinding, :strengths, :record, :accuracy) = insights;
    final others = findings.where((finding) => finding != mainFinding).toList();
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
        if (mainFinding != null) _MainFinding(mainFinding, insights),
        if (findings.isEmpty)
          Padding(padding: const EdgeInsets.all(16), child: Text(l10n.noFindings)),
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
        for (final strength in strengths)
          FindingRow(
            icon: strength.icon,
            color: colors.goodMove,
            title: strength.label(l10n),
            text: strength.aboutIn(l10n, insights),
            topic: strength,
          ),
      ],
    );
  }
}

/// What costs the user the most, and what to do about it.
class _MainFinding extends StatelessWidget {
  const _MainFinding(this.finding, this.insights);

  final Finding finding;
  final Insights insights;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
              FilledButton(
                onPressed: () => context.go(topicLocation(finding)),
                child: Text(l10n.seeGames),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// What the mistakes of the user are made of.
class _Mistakes extends ConsumerWidget {
  const _Mistakes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final insights = ref.watch(insightsProvider);

    List<Widget> rows<T extends Topic>(
      String title,
      List<T> topics,
      String Function(T topic) labelOf,
    ) {
      final counts = [
        for (final topic in topics)
          if (insights.of(topic).length case final count when count > 0)
            (topic: topic, count: count),
      ]..sort((a, b) => b.count.compareTo(a.count));
      return [
        if (counts.isNotEmpty) SectionTitle(title),
        for (final (:topic, :count) in counts)
          CountRow(labelOf(topic), count: count, most: counts.first.count, topic: topic),
      ];
    }

    final ideas = [
      for (final idea in Idea.values)
        if (IdeaUse.values.any((use) => insights.of(IdeaTopic(idea, use)).isNotEmpty)) idea,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (insights.mistakes == 0)
          Padding(padding: const EdgeInsets.all(16), child: Text(l10n.noMistakesFound)),
        ...rows(l10n.whyMistakes, MistakeCause.values, (cause) => cause.label(l10n)),
        ...rows(l10n.whereItHit, Blow.values, (blow) => blow.label(l10n)),
        ...rows(l10n.whatYouMissed, ChanceKind.values, (kind) => kind.label(l10n)),
        if (ideas.isNotEmpty) SectionTitle(l10n.ideasTitle, explanation: l10n.explainIdeas),
        for (final idea in ideas) _IdeaRow(idea, insights),
      ],
    );
  }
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
                      : () => context.go(topicLocation(IdeaTopic(idea, use))),
                  child: Text('${use.label(l10n)} ${insights.of(IdeaTopic(idea, use)).length}'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
