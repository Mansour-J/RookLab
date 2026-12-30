import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';

/// Shows [left] and [right] side by side if there is enough room for that, and below each other otherwise.
class TwoColumns extends StatelessWidget {
  const TwoColumns({
    super.key,
    required this.left,
    required this.right,
    this.minWidth = 400,
    this.gap = 16,
  });

  final List<Widget> left;
  final List<Widget> right;

  /// How much each of them needs.
  final double minWidth;

  final double gap;

  static Widget _column(List<Widget> children) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        columnsIn(context, constraints.maxWidth, minWidth: minWidth) == 1 ||
            left.isEmpty ||
            right.isEmpty
        ? _column([...left, ...right])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: _column(left)),
              SizedBox(width: gap),
              Expanded(child: _column(right)),
            ],
          ),
  );
}

/// Shows [children] in as many columns of at least [minWidth] as there is room for, row by row.
class InColumns extends StatelessWidget {
  const InColumns({super.key, required this.children, required this.minWidth, this.max = 3});

  final List<Widget> children;
  final double minWidth;
  final int max;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = columnsIn(context, constraints.maxWidth, minWidth: minWidth, max: max);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: columns == 1
            ? children
            : [
                for (var start = 0; start < children.length; start += columns)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = start; i < start + columns; i++)
                        Expanded(child: i < children.length ? children[i] : const SizedBox()),
                    ],
                  ),
              ],
      );
    },
  );
}
