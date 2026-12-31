import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/shades.dart';

/// The last weeks as a calendar in which each day has a colour: the more there was on it, the stronger. A column is a
/// week from Monday to Sunday, and there are as many as there is room for, up to a year.
class DayGrid extends StatelessWidget {
  const DayGrid({
    super.key,
    required this.counts,
    required this.today,
    required this.describe,
    required this.summary,
    required this.startLabel,
    required this.less,
    required this.more,
  });

  /// How much there was on each day, by the start of the day.
  final Map<DateTime, int> counts;

  final DateTime today;

  /// What a day says at the pointer.
  final String Function(DateTime day, int count) describe;

  /// All of it in one sentence, for screen readers.
  final String Function(int days, int weeks) summary;

  /// What stands below the first week.
  final String Function(DateTime day) startLabel;

  final String less;
  final String more;

  static const _cell = 14.0;
  static const _gap = 3.0;

  /// From how many on a day has the next colour.
  static const _steps = [1, 10, 20, 40];
  static const _strengths = [0.0, 0.3, 0.5, 0.75, 1.0];

  static Widget _square(Color color) => SizedBox.square(
    dimension: _cell,
    child: DecoratedBox(
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
    ),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final theme = Theme.of(context);
      final small = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
      final weeks = ((constraints.maxWidth + _gap) / (_cell + _gap)).floor().clamp(1, 53);
      DateTime dayAt(int week, int weekday) => DateTime(
        today.year,
        today.month,
        today.day - today.weekday + 1 + weekday - 7 * (weeks - 1 - week),
      );
      final first = dayAt(0, 0);
      final shown = counts.entries.where((it) => it.value > 0 && !it.key.isBefore(first));
      Color colorOf(int count) =>
          theme.colorScheme.shade(_strengths[_steps.where((from) => count >= from).length]);

      Widget cellAt(int week, int weekday) {
        final day = dayAt(week, weekday);
        if (day.isAfter(today)) return const SizedBox.square(dimension: _cell);
        final count = counts[day] ?? 0;
        final square = _square(colorOf(count));
        return count == 0
            ? square
            : Tooltip(message: describe(day, count), excludeFromSemantics: true, child: square);
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            label: summary(shown.length, weeks),
            excludeSemantics: true,
            container: true,
            child: Row(
              spacing: _gap,
              children: [
                for (var week = 0; week < weeks; week++)
                  Column(
                    spacing: _gap,
                    children: [
                      for (var weekday = 0; weekday < DateTime.daysPerWeek; weekday++)
                        cellAt(week, weekday),
                    ],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          ExcludeSemantics(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 16,
              runSpacing: 4,
              children: [
                Text(startLabel(first), style: small),
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: _gap,
                  runSpacing: _gap,
                  children: [
                    Text(less, style: small),
                    for (final strength in _strengths) _square(theme.colorScheme.shade(strength)),
                    Text(more, style: small),
                  ],
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
}
