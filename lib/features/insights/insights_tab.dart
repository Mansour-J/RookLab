import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/features/insights/insight_rows.dart';
import 'package:rooklab/features/insights/insight_sections.dart';
import 'package:rooklab/features/insights/insights_scope.dart';
import 'package:rooklab/features/insights/main_finding.dart';
import 'package:rooklab/features/insights/mistake_sections.dart';
import 'package:rooklab/features/insights/topic_words.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';

/// What the games of a group have in common, the most important first: what to work on, what else costs points, what
/// goes well, why moves were mistakes, and then the numbers.
class InsightsTab extends ConsumerWidget {
  const InsightsTab(
    this.group, {
    super.key,
    required this.path,
    required this.filterButton,
    required this.filterChips,
    required this.analyse,
  });

  final GameGroup group;

  /// Where the pages of the topics are.
  final String path;

  /// Chooses which games count, and shows what is chosen. The page about the player has them.
  final Widget filterButton;
  final Widget filterChips;

  /// Does something about it if too few games have been analysed.
  final Widget analyse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final InsightsState(:games, :open, :done, :total, :isComplete) = ref.watch(
      insightGamesProvider(group),
    );
    if (!isComplete) {
      return _Message(
        icon: Icons.hourglass_top,
        text: l10n.readingYourGames(done, total),
        below: LinearProgressIndicator(value: done / total),
      );
    }
    if (games.length < Insights.minGames) {
      final hasUnknown =
          group is UserGames &&
          games.length + open.length < Insights.minGames &&
          ref.watch(gameLibraryProvider.select((rows) => rows.any((row) => row.userSide == null)));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          filterChips,
          Expanded(
            child: _Message(
              icon: Icons.insights,
              text: [
                l10n.insightsProgress(games.length, Insights.minGames),
                if (hasUnknown) l10n.insightsNeedSide,
              ].join('\n\n'),
              below: analyse,
            ),
          ),
        ],
      );
    }
    return InsightsScope(
      group: group,
      path: path,
      child: SingleChildScrollView(
        key: const PageStorageKey('insights'),
        padding: const EdgeInsets.only(bottom: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            filterChips,
            if (ref.watch(insightsProvider(group).select((it) => it.hasEnough)))
              _Insights(group, path: path, filterButton: filterButton)
            else
              _NothingLeft(group, filterButton: filterButton),
          ],
        ),
      ),
    );
  }
}

/// The filter leaves too few games.
class _NothingLeft extends ConsumerWidget {
  const _NothingLeft(this.group, {required this.filterButton});

  final GameGroup group;
  final Widget filterButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final count = ref.watch(insightsProvider(group).select((it) => it.games.length));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('${l10n.gameCount(count)}. ${l10n.insightsNothingLeft}'),
          const SizedBox(height: 12),
          filterButton,
        ],
      ),
    );
  }
}

class _Insights extends ConsumerWidget {
  const _Insights(this.group, {required this.path, required this.filterButton});

  final GameGroup group;
  final String path;
  final Widget filterButton;

  /// How wide a column is at least. A phone held sideways has room for two.
  static const _minWidth = 375.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final insights = ref.watch(insightsProvider(group));
    final stranger = ref.watch(groupNameProvider(group));
    final first = [
      const SizedBox(height: 12),
      // The texts say "you" to whoever played.
      if (stranger != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Text(
            l10n.youMeans(stranger),
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
      if (insights.findings.isEmpty) Text(l10n.noFindings) else MainFinding(group, path: path),
      _Findings(insights),
    ];
    final why = [...whyMistakes(l10n, insights), _Numbers(insights, filterButton: filterButton)];
    final overTime = [OverTime(insights)];
    final mistakes = moreAboutMistakes(l10n, insights);
    final numbers = numbersOf(l10n, insights);
    return LayoutBuilder(
      builder: (context, constraints) {
        Widget column(List<Widget> children) =>
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: columnsIn(context, constraints.maxWidth, minWidth: _minWidth) == 1
              ? column([...first, ...why, ...overTime, ...mistakes, ...numbers])
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: column([...first, ...mistakes])),
                    const SizedBox(width: 16),
                    Expanded(child: column([...why, ...overTime, ...numbers])),
                  ],
                ),
        );
      },
    );
  }
}

/// What else costs points, and what goes well.
class _Findings extends StatelessWidget {
  const _Findings(this.insights);

  final Insights insights;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final cards = [
      for (final finding in insights.findings)
        if (finding != insights.mainFinding)
          FindingCard(
            icon: finding.icon,
            color: colors.mistake,
            title: finding.titleIn(l10n, insights),
            text: finding.aboutIn(l10n, insights),
            topic: finding,
          ),
      for (final strength in insights.strengths)
        FindingCard(
          icon: strength.icon,
          color: colors.goodMove,
          title: strength.label(l10n),
          text: strength.aboutIn(l10n, insights),
          topic: strength,
        ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = columnsIn(context, constraints.maxWidth, minWidth: 340);
        return Column(
          children: [
            for (var start = 0; start < cards.length; start += columns)
              Padding(
                padding: const EdgeInsets.only(top: _gap),
                // Those side by side are equally high.
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: _gap,
                    children: [
                      for (var i = start; i < start + columns; i++)
                        Expanded(child: i < cards.length ? cards[i] : const SizedBox()),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  static const _gap = 12.0;
}

/// How the games went altogether, next to the button that chooses which of them count.
class _Numbers extends StatelessWidget {
  const _Numbers(this.insights, {required this.filterButton});

  final Insights insights;
  final Widget filterButton;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final Insights(:record, :accuracy) = insights;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              [
                l10n.gameCount(record.games),
                l10n.scoredPercent(percent(record.score, 1)),
                if (accuracy != null) l10n.accuracyInNumbers('${accuracy.round()}'),
              ].join(' · '),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(width: 12),
          filterButton,
        ],
      ),
    );
  }
}

/// Why there is nothing to see yet.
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
