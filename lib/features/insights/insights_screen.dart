import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/insights/insight_filters.dart';
import 'package:rooklab/features/insights/insight_rows.dart';
import 'package:rooklab/features/insights/insights_overview.dart';
import 'package:rooklab/features/insights/insights_scope.dart';
import 'package:rooklab/features/insights/progress_tab.dart';
import 'package:rooklab/features/insights/topic_words.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/insights/missed_chance.dart';
import 'package:rooklab/insights/mistake_cause.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';

/// What the games of a group have in common: what costs points, and what goes well.
class InsightsScreen extends ConsumerWidget {
  const InsightsScreen(
    this.group, {
    super.key,
    required this.path,
    required this.parent,
    this.whoAreYou,
  });

  final GameGroup group;

  /// Where this page is, and where going back leads.
  final String path;
  final String parent;

  /// Finds out whose games those of the user are, if this is about them. Another feature has the players.
  final Widget? whoAreYou;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final InsightsState(:games, :done, :total, :isComplete) = ref.watch(
      insightGamesProvider(group),
    );
    final hasEnough = games.length >= Insights.minGames;
    return InsightsScope(
      group: group,
      path: path,
      child: DefaultTabController(
        length: 3,
        child: PageFrame(
          leading: IconButton(
            onPressed: () => context.go(parent),
            tooltip: l10n.back,
            icon: const Icon(Icons.arrow_back),
          ),
          title: Text(group.titleIn(l10n, ref)),
          top: isComplete && hasEnough
              ? TabBar(
                  tabs: [
                    Tab(text: l10n.overviewTab),
                    Tab(text: l10n.mistakes),
                    Tab(text: l10n.overTimeTab),
                  ],
                )
              : null,
          body: !isComplete
              ? _Message(
                  icon: Icons.hourglass_top,
                  text: l10n.readingYourGames(done, total),
                  below: LinearProgressIndicator(value: done / total),
                )
              : hasEnough
              ? const TabBarView(
                  children: [
                    _Page(isFirst: true, child: InsightsOverview()),
                    _Page(child: _Mistakes()),
                    _Page(child: ProgressTab()),
                  ],
                )
              : _TooFew(whoAreYou: whoAreYou),
        ),
      ),
    );
  }
}

/// A scrolling column that is not wider than is good to read, with the filter on top.
class _Page extends ConsumerWidget {
  const _Page({this.isFirst = false, required this.child});

  final bool isFirst;

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final InsightsScope(:group, :path) = InsightsScope.of(context);
    final hasEnough = ref.watch(insightsProvider(group).select((insights) => insights.hasEnough));
    final count = ref.watch(insightsProvider(group).select((insights) => insights.games.length));
    return SingleChildScrollView(
      child: Center(
        child: ConstrainedBox(
          // As a paragraph would be too wide without columns.
          constraints: BoxConstraints(maxWidth: PageWidth.full.pixels),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // A player has a page of their own that leads there.
              if (isFirst && group is UserGames)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final (page, label, icon) in [
                        ('plays', l10n.openingsPlayed, Icons.account_tree_outlined),
                        ('ratings', l10n.ratings, Icons.show_chart),
                      ])
                        OutlinedButton.icon(
                          onPressed: () => context.go('$path/$page'),
                          icon: Icon(icon),
                          label: Text(label),
                        ),
                    ],
                  ),
                ),
              InsightFilters(group),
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

/// Says why there is nothing to see yet, and offers to do something about it.
class _TooFew extends ConsumerWidget {
  const _TooFew({required this.whoAreYou});

  final Widget? whoAreYou;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final InsightsState(:games, :open) = ref.watch(
      insightGamesProvider(InsightsScope.of(context).group),
    );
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
        ?analysisProblemIn(l10n, ref),
      ].join('\n\n'),
      below: waiting > 0
          ? Text(l10n.analysingGames(waiting), textAlign: TextAlign.center)
          : next.isNotEmpty
          ? FilledButton.icon(
              onPressed: () => ref.read(gameAnalyserProvider.notifier).analyse(next),
              icon: const Icon(Icons.query_stats),
              label: Text(l10n.analyseSomeGames(next.length)),
            )
          : whoAreYou ??
                OutlinedButton.icon(
                  onPressed: () => context.go('/games'),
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

/// What the mistakes of the user are made of.
class _Mistakes extends ConsumerWidget {
  const _Mistakes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final insights = ref.watch(insightsProvider(InsightsScope.of(context).group));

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
        TwoColumns(
          left: [
            ...rows(l10n.whyMistakes, MistakeCause.values, (cause) => cause.label(l10n)),
            ...rows(l10n.whereItHit, Blow.values, (blow) => blow.label(l10n)),
          ],
          right: [
            ...rows(l10n.whatYouMissed, ChanceKind.values, (kind) => kind.label(l10n)),
            if (ideas.isNotEmpty) SectionTitle(l10n.ideasTitle, explanation: l10n.explainIdeas),
            for (final idea in ideas) _IdeaRow(idea, insights),
          ],
        ),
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
