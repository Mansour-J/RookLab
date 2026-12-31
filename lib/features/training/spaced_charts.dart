import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/column_chart.dart';
import 'package:rooklab/design/day_grid.dart';
import 'package:rooklab/design/shades.dart';
import 'package:rooklab/design/share_bar.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/spaced_statistics.dart';

/// How many puzzles of a set are at each stage, as a bar and in numbers.
class StageStatistics extends StatelessWidget {
  const StageStatistics(this.set, {super.key});

  final SpacedSet set;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final stages = [
      for (final (stage, strength, label, about) in [
        (SpacedStage.mastered, 1.0, l10n.stageMastered, l10n.aboutMastered),
        (SpacedStage.known, 0.65, l10n.stageKnown, l10n.aboutKnown),
        (SpacedStage.learning, 0.35, l10n.stageLearning, l10n.aboutLearning),
        (SpacedStage.fresh, 0.0, l10n.stageFresh, null),
      ])
        (count: set.stages[stage]!, color: colors.shade(strength), label: label, about: about),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatisticsTitle(l10n.stagesTitle),
        ShareBar([
          for (final (:count, :color, label: _, about: _) in stages) (count: count, color: color),
        ], height: 16),
        const SizedBox(height: 8),
        for (final (:count, :color, :label, :about) in [
          ...stages,
          if (set.leftOut.isNotEmpty)
            (
              count: set.leftOut.length,
              color: Colors.transparent,
              label: l10n.leftOut,
              about: null,
            ),
        ])
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                children: [
                  SizedBox.square(
                    dimension: 12,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: label,
                        children: [
                          if (about != null)
                            TextSpan(
                              text: '  $about',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Text('$count', style: theme.textTheme.titleSmall),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// How many puzzles come back on each of the next days.
class WeekAhead extends StatelessWidget {
  const WeekAhead(this.statistics, {super.key});

  final SpacedStatistics statistics;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final week = statistics.weekAhead;
    final most = week.map((it) => it.count).reduce((a, b) => a > b ? a : b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatisticsTitle(l10n.weekTitle),
        _About(most == 0 ? l10n.emptyWeek : l10n.aboutWeek),
        if (most > 0) ...[
          const SizedBox(height: 12),
          ColumnChart([
            for (final (index, (:day, :count)) in week.indexed)
              (
                label: index == 0 ? l10n.today : DateFormat.E(locale).format(day),
                value: count.toDouble(),
                text: '$count',
                mark: null,
                description: l10n.dayAndCount(
                  index == 0 ? l10n.today : DateFormat.EEEE(locale).format(day),
                  count,
                ),
              ),
          ], max: most.toDouble()),
        ],
      ],
    );
  }
}

/// How much is still known when it comes back, and whether that is what the user aims for.
class RecallStatistics extends StatelessWidget {
  const RecallStatistics(this.statistics, {super.key, required this.aim});

  final SpacedStatistics statistics;

  /// How many of 100 the user wants to know.
  final int aim;

  /// Within so many points, it is as planned.
  static const _tolerance = 5;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (:known, :count) = statistics.recent;
    final breaks = statistics.byBreak;
    final percent = count == 0 ? 0 : (known / count * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatisticsTitle(l10n.recallTitle),
        if (breaks.isEmpty) _About(l10n.noRecall),
        if (count > 0) ...[
          StatisticsRow(l10n.recallRecent, l10n.recallValue(percent, known, count)),
          StatisticsRow(l10n.recallAim, l10n.percent(aim)),
          const SizedBox(height: 4),
          _About(switch (percent - aim) {
            _ when count < SpacedStatistics.enough => l10n.recallTooFew,
            > _tolerance => l10n.recallAbove,
            < -_tolerance => l10n.recallBelow,
            _ => l10n.recallAsPlanned,
          }),
        ],
        if (breaks.length > 1) ...[
          StatisticsTitle(l10n.byBreakTitle),
          _About(l10n.aboutByBreak),
          const SizedBox(height: 12),
          ColumnChart([
            for (final (:range, :recall) in breaks)
              (
                label: _inWords(l10n, range),
                value: recall.known / recall.count,
                text: l10n.percent((recall.known / recall.count * 100).round()),
                mark: aim / 100,
                description: l10n.breakAndRecall(_inWords(l10n, range), recall.known, recall.count),
              ),
          ], max: 1),
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(width: 28, child: ChartMark()),
              const SizedBox(width: 8),
              Expanded(child: _About('${l10n.recallAim}: ${l10n.percent(aim)}')),
            ],
          ),
        ],
      ],
    );
  }

  static String _inWords(AppLocalizations l10n, BreakRange range) => switch (range) {
    (from: _, to: 1) => '1',
    (:final from, to: null) => l10n.daysFrom(from),
    (:final from, :final to?) => l10n.daysFromTo(from, to),
  };
}

/// On which days the user did something with the set.
class SpacedCalendar extends StatelessWidget {
  const SpacedCalendar(this.statistics, {super.key, required this.today});

  final SpacedStatistics statistics;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatisticsTitle(l10n.calendarTitle),
        DayGrid(
          counts: statistics.byDay,
          today: today,
          describe: (day, count) => l10n.dayAndCount(DateFormat('yyyy-MM-dd').format(day), count),
          summary: l10n.calendarSummary,
          startLabel: DateFormat.yMMM(locale).format,
          less: l10n.less,
          more: l10n.more,
        ),
      ],
    );
  }
}

class _About extends StatelessWidget {
  const _About(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}
