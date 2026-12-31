import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Values over time, with the lowest and the highest next to them.
class LineChart extends StatelessWidget {
  const LineChart(
    this.values, {
    super.key,
    required this.description,
    required this.minRange,
    this.max,
    this.at,
    this.height = 140,
  });

  final List<double> values;

  /// Where each of the values is, from 0 on the left to 1 on the right. Without it, they are equally far apart.
  final List<double>? at;

  final String description;

  /// Smaller differences than this should not look like much.
  final double minRange;

  /// The highest value there can be.
  final double? max;

  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final lowest = values.reduce(math.min);
    final highest = values.reduce(math.max);
    final missing = math.max(0, minRange - (highest - lowest)) / 2;
    var top = highest + missing;
    var bottom = lowest - missing;
    if (max case final max? when top > max) {
      bottom -= top - max;
      top = max;
    }
    return Semantics(
      label: description,
      child: SizedBox(
        height: height,
        child: Row(
          children: [
            Expanded(
              child: CustomPaint(
                size: Size.infinite,
                painter: _LinePainter(
                  values,
                  at: at,
                  top: top,
                  bottom: bottom,
                  line: theme.colorScheme.primary,
                  grid: theme.colorScheme.outlineVariant,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${top.round()}', style: faint),
                Text('${bottom.round()}', style: faint),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(
    this.values, {
    required this.at,
    required this.top,
    required this.bottom,
    required this.line,
    required this.grid,
  });

  final List<double> values;
  final List<double>? at;
  final double top;
  final double bottom;
  final Color line;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()..color = grid;
    for (final y in [0.5, size.height / 2, size.height - 0.5]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    Offset point(int index) => Offset(
      values.length == 1
          ? size.width / 2
          : 4 + (size.width - 8) * (at?[index] ?? index / (values.length - 1)),
      size.height * (top - values[index]) / (top - bottom),
    );
    final path = Path()..moveTo(point(0).dx, point(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(point(i).dx, point(i).dy);
    }
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawCircle(point(values.length - 1), 4, Paint()..color = line);
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.values != values || old.at != at || old.line != line || old.grid != grid;
}
