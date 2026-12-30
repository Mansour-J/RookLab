import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/design/line_chart.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/insights/insight_rows.dart';
import 'package:rooklab/features/insights/insights_scope.dart';
import 'package:rooklab/features/insights/topic_words.dart';
import 'package:rooklab/insights/game_facts.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_speed_words.dart';
import 'package:rooklab/online/online_game.dart';

/// How the user plays over time, in each part of a game, and against whom.
class ProgressTab extends ConsumerWidget {
  const ProgressTab({super.key});

  /// Fewer games in a month say nothing about it.
  static const _minInMonth = 3;

  /// Fewer games of a kind say nothing about it.
  static const _minOfAKind = 3;
  static const _maxOpenings = 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final insights = ref.watch(insightsProvider(InsightsScope.of(context).group));
    final months = insights.months.values.where((it) => it.length >= _minInMonth).toList();
    final accuracies = [
      for (final month in months)
        if ([for (final game in month) ?game.accuracy] case final values when values.isNotEmpty)
          values.reduce((a, b) => a + b) / values.length,
    ];
    final scores = [for (final month in months) 100 * Record(month).score];

    final openings = insights.openings
        .where((it) => it.record.games >= _minOfAKind)
        .take(_maxOpenings);
    final opponents = insights.opponents.entries.where((it) => it.value.length >= _minOfAKind);
    final ratings = _ratings(insights.games);
    final Insights(:timed, :times, :parts, :weakPart) = insights;
    return TwoColumns(
      left: [
        for (final (title, description, values) in [
          (l10n.accuracyByMonth, l10n.accuracyChartDescription, accuracies),
          (l10n.scoreByMonth, l10n.scoreChartDescription, scores),
        ])
          if (values.length > 1) ...[
            SectionTitle(title),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LineChart(values, description: description, minRange: 20, max: 100),
            ),
          ],
        if (months.length < 2)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
            child: Text(l10n.monthsNeeded),
          ),
        if (ratings.isNotEmpty) SectionTitle(l10n.yourRatings),
        for (final (:site, :speed, :now, :change) in ratings)
          NumberRow(
            '${site.title} · ${speed.label(l10n)}',
            ['$now'],
            detail: change == null
                ? null
                : l10n.changeInGames(
                    change > 0 ? '+$change' : '$change'.replaceFirst('-', '−'),
                    _back,
                  ),
          ),
      ],
      right: [
        SectionTitle(l10n.pawnsLostPerMove),
        for (final MapEntry(key: part, value: totals) in parts.entries)
          if (totals.averageLoss case final loss?)
            NumberRow(l10n.partOfGame(part.name), [pawns(loss)], isMarked: part == weakPart),
        if (timed.moves > 0) ...[
          SectionTitle(l10n.timePerMove, explanation: l10n.explainTimePerMove),
          for (final MapEntry(key: time, value: MoveTotals(:moves, :blunders)) in times.entries)
            NumberRow(
              l10n.thinkingTime(time.name),
              ['${percent(moves, timed.moves)}%', '${percent(blunders, timed.blunders)}%'],
              semanticValue: l10n.spokenShares(
                percent(moves, timed.moves),
                percent(blunders, timed.blunders),
              ),
            ),
        ],
        if (openings.isNotEmpty) SectionTitle(l10n.yourOpenings),
        for (final (:key, :record) in openings)
          NumberRow(
            l10n.openingAs(key.name, key.side.name),
            ['${percent(record.score, 1)}%'],
            detail: l10n.recordInWords(record.wins, record.draws, record.losses),
            isMarked: insights.weakOpening?.key == key,
          ),
        if (opponents.isNotEmpty) SectionTitle(l10n.byOpponent),
        for (final MapEntry(key: level, value: games) in opponents)
          if (Record(games) case final record)
            NumberRow(l10n.opponentLevel(level.name), [
              '${percent(record.score, 1)}%',
            ], detail: l10n.recordInWords(record.wins, record.draws, record.losses)),
      ],
    );
  }

  /// How many games ago a rating is compared with that of today.
  static const _back = 30;

  /// The sites and speeds each have ratings of their own.
  static List<({GameSite site, GameSpeed speed, int now, int? change})> _ratings(
    List<InsightGame> games,
  ) {
    final byKind = <(GameSite, GameSpeed), List<InsightGame>>{};
    for (final game in games) {
      final site = GameSite.ofLink(game.row.link);
      if (site == null || game.speed == null || game.facts.rating == null) continue;
      (byKind[(site, game.speed!)] ??= []).add(game);
    }
    final kinds = byKind.entries.where((it) => it.value.length >= _minOfAKind).toList()
      ..sort((a, b) => b.value.length.compareTo(a.value.length));
    return [
      for (final MapEntry(key: (site, speed), value: games) in kinds)
        if ([...games]..sort((a, b) => (b.facts.playedAt ?? '').compareTo(a.facts.playedAt ?? ''))
            case final latestFirst)
          (
            site: site,
            speed: speed,
            now: latestFirst.first.facts.rating!,
            change: latestFirst.length <= _back
                ? null
                : latestFirst.first.facts.rating! - latestFirst[_back].facts.rating!,
          ),
    ];
  }
}
