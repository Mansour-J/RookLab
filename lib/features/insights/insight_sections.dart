import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/design/line_chart.dart';
import 'package:rooklab/features/insights/insight_rows.dart';
import 'package:rooklab/features/insights/topic_words.dart';
import 'package:rooklab/insights/game_facts.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_speed_words.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

/// Fewer games of a kind say nothing about it.
const _minOfAKind = 3;
const _maxOpenings = 8;

/// How the accuracy, the points and the ratings changed.
class OverTime extends ConsumerWidget {
  const OverTime(this.insights, {super.key});

  final Insights insights;

  /// Fewer games in a month say nothing about it.
  static const _minInMonth = 3;

  /// How many games ago a rating is compared with that of today.
  static const _back = 30;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final accuracies = <(String, double)>[];
    final scores = <(String, double)>[];
    for (final MapEntry(key: month, value: games) in insights.months.entries) {
      if (games.length < _minInMonth) continue;
      scores.add((month, 100 * Record(games).score));
      if ([for (final game in games) ?game.accuracy] case final values when values.isNotEmpty) {
        accuracies.add((month, values.reduce((a, b) => a + b) / values.length));
      }
    }
    final charts = [
      if (accuracies.length > 1) (l10n.accuracyByMonth, l10n.accuracyChartDescription, accuracies),
      if (scores.length > 1) (l10n.scoreByMonth, l10n.scoreChartDescription, scores),
    ];
    final ratings = _ratings(insights.games);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(l10n.overTime),
        if (charts.isEmpty) Text(l10n.monthsNeeded),
        for (final (index, (title, description, months)) in charts.indexed)
          Padding(
            padding: EdgeInsets.only(top: index == 0 ? 0 : 12),
            child: _MonthChart(
              title,
              description: description,
              months: months,
              now: ref.read(clockProvider)(),
            ),
          ),
        if (ratings.isNotEmpty) ...[
          SectionTitle(l10n.yourRatings),
          SectionCard([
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
          ]),
        ],
      ],
    );
  }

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

/// A share in each month, in percent, with that of the last month in numbers.
class _MonthChart extends StatelessWidget {
  const _MonthChart(
    this.title, {
    required this.description,
    required this.months,
    required this.now,
  });

  final String title;
  final String description;

  /// Such as `2025-12`, the oldest first.
  final List<(String, double)> months;

  final DateTime now;

  String _nameOf(String month, AppLocalizations l10n) {
    final [year, number] = [for (final part in month.split('-')) int.parse(part)];
    final date = DateTime(year, number);
    return year == now.year ? l10n.monthName(date) : l10n.monthAndYear(date);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return SectionCard([
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Column(
          children: [
            MergeSemantics(
              child: Row(
                children: [
                  Expanded(child: Text(title, style: theme.textTheme.bodyMedium)),
                  Text('${months.last.$2.round()}%', style: theme.textTheme.titleSmall),
                ],
              ),
            ),
            const SizedBox(height: 8),
            LineChart(
              [for (final (_, value) in months) value],
              description: description,
              minRange: 20,
              max: 100,
              height: 80,
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(child: Text(_nameOf(months.first.$1, l10n), style: faint)),
                Text(_nameOf(months.last.$1, l10n), style: faint),
              ],
            ),
          ],
        ),
      ),
    ]);
  }
}

/// How the games went in each of their parts, with little time, in each opening, and against whom.
List<Widget> numbersOf(AppLocalizations l10n, Insights insights) {
  final Insights(:timed, :times, :parts, :weakPart) = insights;
  final openings = insights.openings
      .where((it) => it.record.games >= _minOfAKind)
      .take(_maxOpenings);
  final opponents = insights.opponents.entries.where((it) => it.value.length >= _minOfAKind);
  return [
    SectionTitle(l10n.pawnsLostPerMove),
    SectionCard([
      for (final MapEntry(key: part, value: totals) in parts.entries)
        if (totals.averageLoss case final loss?)
          NumberRow(l10n.partOfGame(part.name), [pawns(loss)], isMarked: part == weakPart),
    ]),
    if (timed.moves > 0) ...[
      SectionTitle(l10n.timePerMove, explanation: l10n.explainTimePerMove),
      SectionCard([
        for (final MapEntry(key: time, value: MoveTotals(:moves, :blunders)) in times.entries)
          NumberRow(
            l10n.thinkingTime(time.name),
            ['${percent(moves, timed.moves)}%', '${percent(blunders, timed.blunders)}%'],
            semanticValue: l10n.spokenShares(
              percent(moves, timed.moves),
              percent(blunders, timed.blunders),
            ),
          ),
      ]),
    ],
    if (openings.isNotEmpty) ...[
      SectionTitle(l10n.yourOpenings),
      SectionCard([
        for (final (:key, :record) in openings)
          NumberRow(
            l10n.openingAs(key.name, key.side.name),
            ['${percent(record.score, 1)}%'],
            detail: l10n.recordInWords(record.wins, record.draws, record.losses),
            isMarked: insights.weakOpening?.key == key,
          ),
      ]),
    ],
    if (opponents.isNotEmpty) ...[
      SectionTitle(l10n.byOpponent),
      SectionCard([
        for (final MapEntry(key: level, value: games) in opponents)
          if (Record(games) case final record)
            NumberRow(l10n.opponentLevel(level.name), [
              '${percent(record.score, 1)}%',
            ], detail: l10n.recordInWords(record.wins, record.draws, record.losses)),
      ]),
    ],
  ];
}
