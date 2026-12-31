import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/column_chart.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/woodpecker.dart';

/// Above a part of the statistics.
class StatisticsTitle extends StatelessWidget {
  const StatisticsTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28, bottom: 8),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleMedium),
    ),
  );
}

/// Something and its number.
class StatisticsRow extends StatelessWidget {
  const StatisticsRow(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 16),
          Text(value, style: Theme.of(context).textTheme.titleSmall),
        ],
      ),
    ),
  );
}

/// The cycles of the plan as a row of circles: those that are done, the one that the user is in, and those to come.
class CycleSteps extends StatelessWidget {
  const CycleSteps(this.set, {super.key});

  final WoodpeckerSet set;

  static const _size = 32.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final done = set.finished.length;
    final open = set.open;
    final count = done + (open == null ? 0 : 1) > set.plan.cycles
        ? done + (open == null ? 0 : 1)
        : set.plan.cycles;
    return Semantics(
      label: l10n.cyclesDoneOf(done, set.plan.cycles),
      excludeSemantics: true,
      child: MediaQuery.withNoTextScaling(
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (var place = 0; place < count; place++)
              SizedBox.square(
                dimension: _size,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: place < done
                            ? 1
                            : place == done && open != null
                            ? open.done / set.size
                            : 0,
                        strokeWidth: 3,
                        color: place < done ? colors.goodMove : colors.primary,
                        backgroundColor: colors.surfaceContainerHighest,
                      ),
                    ),
                    if (place < done)
                      Icon(Icons.check, size: 18, color: colors.goodMove)
                    else
                      Text(
                        '${place + 1}',
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: place == done ? colors.onSurface : colors.onSurfaceVariant,
                          fontWeight: place == done ? FontWeight.w700 : null,
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// How many puzzles were solved and missed in a cycle, and how many are left, as a bar. The numbers are always next to
/// it, so it says nothing to screen readers.
class CycleBar extends StatelessWidget {
  const CycleBar(this.cycle, {super.key, required this.size});

  final Cycle cycle;

  /// How many puzzles the set has.
  final int size;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: 8,
        child: Row(
          spacing: 2,
          children: [
            for (final (count, color) in [
              (cycle.solved, colors.goodMove),
              (cycle.missed, colors.blunder),
              (size - cycle.done, colors.surfaceContainerHighest),
            ])
              if (count > 0)
                Expanded(
                  flex: count,
                  child: ColoredBox(color: color, child: const SizedBox.expand()),
                ),
          ],
        ),
      ),
    );
  }
}

/// The three numbers of a cycle, compared with the one before.
class CycleNumbers extends StatelessWidget {
  const CycleNumbers(this.cycle, {super.key});

  final Cycle cycle;

  /// By how much [value] is more than [before], in per cent.
  static int _change(Duration value, Duration before) =>
      ((value.inMilliseconds / before.inMilliseconds - 1) * 100).round();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final before = cycle.before;

    ({String text, bool isBetter})? compareTime(Duration value, Duration? before, int number) {
      if (before == null || before == Duration.zero) return null;
      final change = _change(value, before);
      return (
        text: switch (change) {
          0 => l10n.asInCycle(number),
          < 0 => l10n.lessTime(-change, number),
          _ => l10n.moreTime(change, number),
        },
        isBetter: change < 0,
      );
    }

    final points = before == null
        ? 0
        : (cycle.accuracy * 100).round() - (before.accuracy * 100).round();
    final numbers = [
      _Number(
        label: l10n.solvedAtOnce,
        value: l10n.percent((cycle.accuracy * 100).round()),
        comparison: before == null
            ? null
            : (
                text: switch (points) {
                  0 => l10n.asInCycle(before.number),
                  > 0 => l10n.pointsMore(points, before.number),
                  _ => l10n.pointsLess(-points, before.number),
                },
                isBetter: points > 0,
              ),
      ),
      _Number(
        label: l10n.timePerPuzzle,
        value: cycle.average.inWords(l10n),
        comparison: compareTime(cycle.average, before?.average, before?.number ?? 0),
      ),
      _Number(
        label: l10n.totalTime,
        value: cycle.time.inWords(l10n),
        // As long as the cycle goes on, that would say nothing.
        comparison: cycle.isOver && cycle.done == before?.done
            ? compareTime(cycle.time, before?.time, before?.number ?? 0)
            : null,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatisticsTitle(l10n.cycleNumber(cycle.number)),
        LayoutBuilder(
          builder: (context, constraints) =>
              columnsIn(context, constraints.maxWidth, minWidth: 108, max: 3) == 3
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 12,
                  children: [for (final number in numbers) Expanded(child: number)],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: numbers,
                ),
        ),
      ],
    );
  }
}

class _Number extends StatelessWidget {
  const _Number({required this.label, required this.value, required this.comparison});

  final String label;
  final String value;
  final ({String text, bool isBetter})? comparison;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
          Text(value, style: theme.textTheme.headlineSmall),
          if (comparison case (:final text, :final isBetter))
            Text(
              text,
              style: theme.textTheme.bodySmall?.copyWith(
                color: isBetter ? colors.goodMove : colors.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }
}

/// How the time for a puzzle and the number of solved ones changed from cycle to cycle. Two charts, because they have
/// nothing in common but the cycles.
class CycleCharts extends StatelessWidget {
  const CycleCharts(this.set, {super.key});

  final WoodpeckerSet set;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final cycles = set.finished;
    final goals = [for (final cycle in cycles) cycle.goalOf(set.plan)];
    final longest = [
      for (final cycle in cycles) cycle.average,
      ...goals.nonNulls,
    ].reduce((a, b) => a > b ? a : b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatisticsTitle(l10n.timeByCycle),
        // Once all are done, this stands at the top of the page.
        if (cycles.length < set.plan.cycles) ...[
          Text(
            l10n.fromFirstToLast(
              cycles.first.average.inWords(l10n),
              cycles.last.average.inWords(l10n),
              cycles.last.number,
            ),
          ),
          const SizedBox(height: 12),
        ],
        ColumnChart([
          for (final (index, cycle) in cycles.indexed)
            (
              label: '${cycle.number}',
              value: cycle.average.inMilliseconds.toDouble(),
              text: cycle.average.inWords(l10n),
              mark: goals[index]?.inMilliseconds.toDouble(),
              description: [
                l10n.cycleNumber(cycle.number),
                switch (goals[index]) {
                  final goal? => l10n.goalReached(cycle.average.inWords(l10n), goal.inWords(l10n)),
                  null => cycle.average.inWords(l10n),
                },
              ].join(': '),
            ),
        ], max: longest.inMilliseconds.toDouble()),
        if (goals.nonNulls.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const SizedBox(width: 28, child: ChartMark()),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${l10n.goalMark}: ${l10n.planGoal('${set.plan.goal}')}',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ],
        StatisticsTitle(l10n.solvedByCycle),
        ColumnChart([
          for (final cycle in cycles)
            (
              label: '${cycle.number}',
              value: cycle.accuracy,
              text: l10n.percent((cycle.accuracy * 100).round()),
              mark: null,
              description: [
                l10n.cycleNumber(cycle.number),
                l10n.solvedAndMissed(cycle.solved, cycle.missed),
              ].join(': '),
            ),
        ], max: 1),
      ],
    );
  }
}

/// All cycles with their numbers, the latest first.
class CycleList extends StatelessWidget {
  const CycleList(this.set, {super.key});

  final WoodpeckerSet set;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final date = DateFormat('yyyy-MM-dd');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatisticsTitle(l10n.allCycles),
        for (final cycle in set.cycles.reversed)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 4,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 16,
                    children: [
                      Text(l10n.cycleNumber(cycle.number), style: theme.textTheme.titleSmall),
                      Text(
                        [
                          l10n.percent((cycle.accuracy * 100).round()),
                          cycle.average.inWords(l10n),
                          cycle.time.inWords(l10n),
                        ].join(' · '),
                        // In the order of the three numbers above.
                        semanticsLabel: [
                          '${l10n.solvedAtOnce}: ${l10n.percent((cycle.accuracy * 100).round())}',
                          '${l10n.timePerPuzzle}: ${cycle.average.inWords(l10n)}',
                          '${l10n.totalTime}: ${cycle.time.inWords(l10n)}',
                        ].join(', '),
                        style: theme.textTheme.titleSmall,
                      ),
                    ],
                  ),
                  CycleBar(cycle, size: set.size),
                  Text(
                    [
                      date.format(cycle.lastAt),
                      l10n.solvedAndMissed(cycle.solved, cycle.missed),
                    ].join(' · '),
                    style: faint,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
