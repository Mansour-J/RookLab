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
  const ColumnChart(this.columns, {super.key, required this.max});

  final List<ChartColumn> columns;

  /// What would fill the whole height.
  final double max;

  static const _height = 120.0;
  static const _widest = 44.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final theme = Theme.of(context);
      final scaler = MediaQuery.textScalerOf(context);
      final each = constraints.maxWidth / columns.length;
      // Numbers that do not fit next to each other are in the table below, and at the pointer.
      final hasTexts = each >= scaler.scale(46);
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
                          _Bar(column, max: max),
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
                          if (hasLabels) Text(column.label, style: small, maxLines: 1),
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
  const _Bar(this.column, {required this.max});

  final ChartColumn column;
  final double max;

  /// Of the line across it.
  static const _thickness = 2.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    double heightOf(double value) => ColumnChart._height * (value / max).clamp(0, 1);
    final height = heightOf(column.value);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: ColumnChart._widest),
      child: SizedBox(
        height: ColumnChart._height,
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            FractionallySizedBox(
              widthFactor: 0.7,
              child: SizedBox(
                height: height < 2 ? 2 : height,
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
                bottom: heightOf(mark) - _thickness / 2,
                child: ChartMark(isOnColumn: mark < column.value),
              ),
          ],
        ),
      ),
    );
  }
}

/// The dashed line across a column. Also explains itself in a legend.
class ChartMark extends StatelessWidget {
  const ChartMark({super.key, this.isOnColumn = false});

  /// Whether the colour of a column is behind most of it.
  final bool isOnColumn;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: const Size(double.infinity, _Bar._thickness),
    painter: _DashPainter(
      Theme.of(context).colorScheme.onSurface,
      behind: Theme.of(context).colorScheme.surface,
    ),
  );
}

class _DashPainter extends CustomPainter {
  const _DashPainter(this.color, {required this.behind});

  final Color color;

  /// Around the dashes, so that they can be seen on every colour.
  final Color behind;

  @override
  void paint(Canvas canvas, Size size) {
    const dash = 5.0;
    const gap = 3.0;
    for (var left = 0.0; left < size.width; left += dash + gap) {
      final right = left + dash > size.width ? size.width : left + dash;
      final rect = Rect.fromLTRB(left, 0, right, size.height);
      canvas
        ..drawRect(rect.inflate(1), Paint()..color = behind)
        ..drawRect(rect, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.color != color || old.behind != behind;
}
