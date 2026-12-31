import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';

/// Shows [left] and [right] side by side if there is enough room for that, and below each other otherwise.
class TwoColumns extends StatelessWidget {
  const TwoColumns({
    super.key,
    required this.left,
    required this.right,
    this.last = const [],
    this.minWidth = 400,
    this.gap = 16,
    this.between = 0,
  });

  final List<Widget> left;
  final List<Widget> right;

  /// What comes after both of them if they are below each other. Side by side, it is below the [left].
  final List<Widget> last;

  /// How much each of them needs.
  final double minWidth;

  final double gap;

  /// How far the [right] is from the [left] if it is below it.
  final double between;

  static Widget _column(List<Widget> children) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        columnsIn(context, constraints.maxWidth, minWidth: minWidth) == 1 ||
            left.isEmpty ||
            right.isEmpty
        ? _column([...left, if (between > 0) SizedBox(height: between), ...right, ...last])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _column([...left, ...last])),
              SizedBox(width: gap),
              Expanded(child: _column(right)),
            ],
          ),
  );
}

/// Shows [children] in as many columns of at least [minWidth] as there is room for, row by row.
class InColumns extends StatelessWidget {
  const InColumns({
    super.key,
    required this.children,
    required this.minWidth,
    this.max = 3,
    this.gap = 0,
    this.isEven = false,
  });

  final List<Widget> children;
  final double minWidth;
  final int max;

  /// Between them, in both directions.
  final double gap;

  /// Whether those in one row are as high as the highest of them, as cards should be. None of them can have a
  /// [LayoutBuilder] then.
  final bool isEven;

  Widget _row(List<Widget> children) => isEven
      ? IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: gap,
            children: children,
          ),
        )
      : Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: gap, children: children);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = columnsIn(context, constraints.maxWidth, minWidth: minWidth, max: max);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: gap,
        children: columns == 1
            ? children
            : [
                for (var start = 0; start < children.length; start += columns)
                  _row([
                    for (var i = start; i < start + columns; i++)
                      Expanded(child: i < children.length ? children[i] : const SizedBox()),
                  ]),
              ],
      );
    },
  );
}
