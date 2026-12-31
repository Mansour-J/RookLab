import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/line_chart.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/puzzle_sets.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';

const progressLocation = '/training/progress';

/// The address of puzzles about a [theme], from which going back leads to the progress.
String themeLocation(PuzzleTheme theme) => '$progressLocation/puzzles?theme=${theme.name}';

/// Something about the progress, on a surface of its own.
class ProgressPart extends StatelessWidget {
  const ProgressPart({super.key, this.title, this.padding = 16, required this.children});

  final String? title;

  /// On the left and on the right. Less if the [children] can be tapped, and have some themselves.
  final double padding;

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title case final title?)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
            child: Semantics(
              header: true,
              child: Text(title, style: Theme.of(context).textTheme.titleMedium),
            ),
          ),
        Card(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: padding, vertical: padding == 0 ? 8 : 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      ],
    ),
  );
}

/// Values over time, with the days of the first and the last below them. If one of the days is not known, they are only
/// in their order.
class DatedChart extends ConsumerWidget {
  const DatedChart(
    this.values, {
    super.key,
    required this.description,
    required this.minRange,
    this.max,
  });

  /// At least one, the oldest first.
  final List<({DateTime? at, double value})> values;

  final String description;
  final double minRange;
  final double? max;

  /// Where each of the values is, from 0 to 1. Those of a day are spread over it. Otherwise they would all be in one
  /// place, and for somebody who has just begun, there would be no line at all.
  static List<double>? _placesOf(List<DateTime> times) {
    final days = [for (final time in times) daysBetween(times.first, time)];
    final counts = <int, int>{};
    for (final day in days) {
      counts.update(day, (it) => it + 1, ifAbsent: () => 1);
    }
    final seen = <int, int>{};
    final places = [
      for (final day in days)
        day + (seen.update(day, (it) => it + 1, ifAbsent: () => 0)) / counts[day]!,
    ];
    return places.last == 0 ? null : [for (final place in places) place / places.last];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final today = ref.watch(trainingProvider.select((state) => state.today));
    final locale = Localizations.localeOf(context).toString();
    String inWords(DateTime day) => day == today
        ? l10n.today
        : DateFormat(day.year == today.year ? 'd MMMM' : 'd MMMM yyyy', locale).format(day);
    final times = [for (final (:at, value: _) in values) ?at];
    final isDated = times.length == values.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LineChart(
          [for (final (at: _, :value) in values) value],
          at: isDated ? _placesOf(times) : null,
          description: description,
          minRange: minRange,
          max: max,
        ),
        if (isDated) ...[
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: 16,
            children: [
              for (final day in {dayOf(times.first), dayOf(times.last)})
                Text(inWords(day), style: faint),
            ],
          ),
        ],
      ],
    );
  }
}

/// How puzzles about a theme went: its name, the numbers right beside it, and a bar.
class ThemeBar extends StatelessWidget {
  const ThemeBar(this.result, {super.key});

  final ThemeResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final (theme: about, :solved, :count) = result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Text(about.label(l10n), style: theme.textTheme.titleSmall),
            Text(
              count == 0 ? l10n.notTriedYet : l10n.solvedOf(solved, count),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // The numbers say it too.
        ExcludeSemantics(
          child: LinearProgressIndicator(
            value: count == 0 ? 0 : solved / count,
            minHeight: 6,
            borderRadius: const BorderRadius.all(Radius.circular(3)),
            backgroundColor: theme.colorScheme.surfaceContainerHighest,
          ),
        ),
      ],
    );
  }
}

/// A theme in a list of them, which leads to its puzzles.
class ThemeRow extends StatelessWidget {
  const ThemeRow(this.result, {super.key});

  final ThemeResult result;

  @override
  Widget build(BuildContext context) => AsButton(
    child: InkWell(
      onTap: () => context.go(themeLocation(result.theme)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
        child: Row(
          children: [
            Expanded(child: ThemeBar(result)),
            const SizedBox(width: 12),
            Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ],
        ),
      ),
    ),
  );
}
