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

/// The three numbers of a cycle, compared with the one before and with the first.
class CycleNumbers extends StatelessWidget {
  const CycleNumbers(this.cycle, {super.key, required this.first, required this.history});

  final Cycle cycle;
  final Cycle first;
  final SetHistory history;

  static int _percent(int part, int count) => (part / count * 100).round();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final before = cycle.before;
    final same = before == null ? null : history.compare(cycle.number, before: before.number);
    final numbers = [
      _Number(
        label: l10n.solvedAtOnce,
        value: l10n.percent((cycle.accuracy * 100).round()),
        comparison: same == null
            ? null
            : _comparePoints(
                l10n,
                _percent(same.solved, same.count) - _percent(same.solvedBefore, same.count),
                before!.number,
              ),
      ),
      _Number(
        label: l10n.timePerPuzzle,
        value: cycle.average.inWords(l10n),
        comparison: same == null || same.timeBefore == Duration.zero
            ? null
            : _compareTime(
                l10n,
                ((same.time.inMilliseconds / same.timeBefore.inMilliseconds - 1) * 100).round(),
                before!.number,
              ),
      ),
      _Number(
        label: l10n.totalTime,
        value: cycle.time.inWords(l10n),
        // As long as the cycle goes on, that would say nothing.
        comparison: before == null || !cycle.isOver
            ? null
            : (text: l10n.timeInCycle(first.time.inWords(l10n), first.number), isBetter: false),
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
        if (same != null && (same.count < before!.done || same.count < cycle.done)) ...[
          const SizedBox(height: 8),
          Text(
            l10n.comparedBySame(same.count),
            style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }

  static _Compared _comparePoints(AppLocalizations l10n, int points, int number) => (
    text: switch (points) {
      0 => l10n.asInCycle(number),
      > 0 => l10n.pointsMore(points, number),
      _ => l10n.pointsLess(-points, number),
    },
    isBetter: points > 0,
  );

  static _Compared _compareTime(AppLocalizations l10n, int percent, int number) => (
    text: switch (percent) {
      0 => l10n.asInCycle(number),
      < 0 => l10n.lessTime(-percent, number),
      _ => l10n.moreTime(percent, number),
    },
    isBetter: percent < 0,
  );
}

/// What a number is compared with, in words, and whether that is good news.
typedef _Compared = ({String text, bool isBetter});

class _Number extends StatelessWidget {
  const _Number({required this.label, required this.value, required this.comparison});

  final String label;
  final String value;
  final _Compared? comparison;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return MergeSemantics(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant)),
          // One that is too long for its place gets smaller, rather than breaking in the middle.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, style: theme.textTheme.headlineSmall),
          ),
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
