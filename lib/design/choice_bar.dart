import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/selection_feedback.dart';

/// One option of a [ChoiceBar].
typedef Choice<T> = ({T value, String label, IconData? icon});

/// A choice between a few options next to each other. If there is no room for that, the icons are left
/// out, and if that does not help, the options are below each other.
class ChoiceBar<T> extends StatelessWidget {
  const ChoiceBar({
    super.key,
    required this.choices,
    required this.selected,
    required this.onSelected,
  });

  final List<Choice<T>> choices;
  final T selected;
  final ValueChanged<T> onSelected;

  /// The room that a button needs besides its label.
  static const _padding = 26.0;
  static const _iconWidth = 30.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final widest = choices.map((choice) => _widthOf(context, choice.label)).reduce(math.max);
      final room = constraints.maxWidth / choices.length - _padding;
      final isRow = widest <= room;
      final hasIcons = !isRow || widest + _iconWidth <= room;
      return SegmentedButton<T>(
        direction: isRow ? Axis.horizontal : Axis.vertical,
        showSelectedIcon: false,
        segments: [
          for (final (:value, :label, :icon) in choices)
            ButtonSegment(
              value: value,
              icon: icon != null && hasIcons ? Icon(icon) : null,
              label: isRow
                  ? Text(label)
                  // Large text can need more than one line.
                  : ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth - _padding - (icon == null ? 0 : _iconWidth),
                      ),
                      child: Text(label, textAlign: TextAlign.center),
                    ),
            ),
        ],
        selected: {selected},
        onSelectionChanged: (selection) {
          onSelected(selection.single);
          SelectionFeedback.give(context);
        },
      );
    },
  );

  static double _widthOf(BuildContext context, String label) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: Theme.of(context).textTheme.labelLarge),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}
