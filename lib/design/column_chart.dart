import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// One column of a [ColumnChart].
typedef ChartColumn = ({
  /// What is below it.
  String label,
  double value,

  /// The [value] in words.
  String text,

  /// Where a line across the column is.
  double? mark,

  /// All of it in one sentence, for screen readers and the pointer.
  String description,
});

/// A few values one after the other, such as the results of several attempts. They all stand on zero, so that half as
/// much looks like half as much.
class ColumnChart extends StatelessWidget {
  const ColumnChart(
    this.columns, {
    super.key,
    required this.max,
    this.height = 120,
    this.textWidth = 46,
  });

  final List<ChartColumn> columns;

  /// What would fill the whole height.
  final double max;

  /// How high a column is that has the [max].
  final double height;

  /// How much room a text needs.
  final double textWidth;

  static const _widest = 44.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final theme = Theme.of(context);
      final scaler = MediaQuery.textScalerOf(context);
      final each = constraints.maxWidth / columns.length;
      // Numbers that do not fit next to each other are in the table below, and at the pointer.
      final hasTexts = each >= scaler.scale(textWidth);
      final hasLabels = each >= scaler.scale(18);
      final small = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final column in columns)
                Expanded(
                  child: Tooltip(
                    message: column.description,
                    excludeFromSemantics: true,
                    child: Semantics(
                      container: true,
                      label: column.description,
                      excludeSemantics: true,
                      child: Column(
                        children: [
                          _Bar(column, max: max, height: height),
                          Divider(height: 1, color: theme.colorScheme.outlineVariant),
                          const SizedBox(height: 4),
                          // Not on the column, where the line would run through it.
                          if (hasTexts)
                            Text(
                              column.text,
                              style: theme.textTheme.labelLarge,
                              maxLines: 1,
                              softWrap: false,
                            ),
                          if (hasLabels)
                            // Half a word would be hard to guess.
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(column.label, style: small, maxLines: 1),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      );
    },
  );
}

class _Bar extends StatelessWidget {
  const _Bar(this.column, {required this.max, required this.height});

  final ChartColumn column;
  final double max;
  final double height;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    double heightOf(double value) => height * (value / max).clamp(0, 1);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: ColumnChart._widest),
      child: SizedBox(
        width: double.infinity,
        height: height,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            FractionallySizedBox(
              widthFactor: 0.7,
              child: SizedBox(
                height: math.max(2, heightOf(column.value)),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                  ),
                ),
              ),
            ),
            if (column.mark case final mark?)
              Positioned(
                left: 0,
                right: 0,
                bottom: heightOf(mark) - ChartMark.height / 2,
                child: const ChartMark(),
              ),
          ],
        ),
      ),
    );
  }
}

/// The line across a column. Also explains itself in a legend.
class ChartMark extends StatelessWidget {
  const ChartMark({super.key});

  static const height = 6.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return SizedBox(
      height: height,
      // The colour of the card is around the line, so that it can be seen on a column of any colour.
      child: ColoredBox(
        color: Theme.of(context).cardTheme.color ?? colors.surface,
        child: Center(
          child: SizedBox(
            height: 2,
            width: double.infinity,
            child: ColoredBox(color: colors.onSurface),
          ),
        ),
      ),
    );
  }
}
