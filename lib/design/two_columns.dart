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
