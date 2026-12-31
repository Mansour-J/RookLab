import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/column_chart.dart';
import 'package:rooklab/design/day_grid.dart';
import 'package:rooklab/design/folding_line.dart';
import 'package:rooklab/design/shades.dart';
import 'package:rooklab/design/share_bar.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/spaced_statistics.dart';

/// How many puzzles of a set are at each stage: a bar and the most important numbers, and below that all of them.
class StageStatistics extends StatefulWidget {
  const StageStatistics(this.set, {super.key});

  final SpacedSet set;

  @override
  State<StageStatistics> createState() => _StageStatisticsState();
}

class _StageStatisticsState extends State<StageStatistics> {
  bool _isOpen = false;

  /// The numbers in a text stand out.
  static TextSpan _withNumbers(String text) {
    final parts = <TextSpan>[];
    text.splitMapJoin(
      RegExp(r'\d+'),
      onMatch: (match) {
        parts.add(
          TextSpan(
            text: match[0],
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        );
        return '';
      },
      onNonMatch: (other) {
        parts.add(TextSpan(text: other));
        return '';
      },
    );
    return TextSpan(children: parts);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final set = widget.set;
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
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: ShareBar([
            for (final (:count, :color, label: _, about: _) in stages) (count: count, color: color),
          ], height: 16),
        ),
        FoldingLine(
          label: Text.rich(
            _withNumbers(
              l10n.stagesInShort(
                set.known,
                set.stages[SpacedStage.learning]!,
                set.stages[SpacedStage.fresh]!,
              ),
            ),
          ),
          isOpen: _isOpen,
          onTap: () => setState(() => _isOpen = !_isOpen),
          child: Column(
            children: [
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
                _Stage(count: count, color: color, label: label, about: about),
            ],
          ),
        ),
      ],
    );
  }
}

/// How many puzzles are at one stage, and what that means.
class _Stage extends StatelessWidget {
  const _Stage({
    required this.count,
    required this.color,
    required this.label,
    required this.about,
  });

  final int count;
  final Color color;
  final String label;
  final String? about;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 12,
              child: DecoratedBox(
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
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
                          color: theme.colorScheme.onSurfaceVariant,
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
    if (most == 0) return _About(l10n.emptyWeek);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColumnChart(
          [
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
          ],
          max: most.toDouble(),
          height: 64,
          textWidth: 40,
        ),
        const SizedBox(height: 8),
        _About(l10n.aboutWeek),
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

  static int _percentOf(Recall recall) => (recall.known / recall.count * 100).round();

  /// How the last days compare with the [aim]: "asPlanned", "above" or "below", and "other" if nobody can tell yet.
  static String _verdictOn(Recall recent, int aim) => switch (_percentOf(recent) - aim) {
    _ when recent.count < SpacedStatistics.enough => 'other',
    > _tolerance => 'above',
    < -_tolerance => 'below',
    _ => 'asPlanned',
  };

  /// The most important part of it. Null as long as nothing came back.
  static String? inShort(AppLocalizations l10n, SpacedStatistics statistics, {required int aim}) =>
      statistics.recent.count == 0
      ? null
      : l10n.recallInShort(_percentOf(statistics.recent), _verdictOn(statistics.recent, aim));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final recent = statistics.recent;
    final breaks = statistics.byBreak;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (breaks.isEmpty) _About(l10n.noRecall),
        if (recent.count > 0) ...[
          StatisticsRow(
            l10n.recallRecent,
            l10n.recallValue(_percentOf(recent), recent.known, recent.count),
          ),
          StatisticsRow(l10n.recallAim, l10n.percent(aim)),
          const SizedBox(height: 4),
          _About(switch (_verdictOn(recent, aim)) {
            'above' => l10n.recallAbove,
            'below' => l10n.recallBelow,
            'asPlanned' => l10n.recallAsPlanned,
            _ => l10n.recallTooFew,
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
                text: l10n.percent(_percentOf(recall)),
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
    return DayGrid(
      counts: statistics.byDay,
      today: today,
      describe: (day, count) => l10n.dayAndCount(DateFormat('yyyy-MM-dd').format(day), count),
      summary: l10n.calendarSummary,
      startLabel: DateFormat.yMMM(locale).format,
      less: l10n.less,
      more: l10n.more,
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
