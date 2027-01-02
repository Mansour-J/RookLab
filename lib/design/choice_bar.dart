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
      final widest = choices.map((choice) => _sizeOf(context, choice.label).width).reduce(math.max);
      final room = constraints.maxWidth / choices.length - _padding;
      final isRow = widest <= room;
      final hasIcons = !isRow || widest + _iconWidth <= room;
      // Large text can need more than one line, which [SegmentedButton] does not expect.
      double roomBelow(Choice<T> choice) =>
          math.max(0, constraints.maxWidth - _padding - (choice.icon == null ? 0 : _iconWidth));
      final tallest = choices
          .map((choice) => _sizeOf(context, choice.label, roomBelow(choice)).height)
          .reduce(math.max);
      return SegmentedButton<T>(
        direction: isRow ? Axis.horizontal : Axis.vertical,
        showSelectedIcon: false,
        segments: [
          for (final choice in choices)
            ButtonSegment(
              value: choice.value,
              icon: choice.icon != null && hasIcons ? Icon(choice.icon) : null,
              label: isRow
                  ? Text(choice.label)
                  : ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: roomBelow(choice),
                        minHeight: tallest,
                        maxHeight: tallest,
                      ),
                      child: Center(
                        widthFactor: 1,
                        child: Text(choice.label, textAlign: TextAlign.center),
                      ),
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

  static Size _sizeOf(BuildContext context, String label, [double maxWidth = double.infinity]) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: Theme.of(context).textTheme.labelLarge),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout(maxWidth: maxWidth);
    final size = painter.size;
    painter.dispose();
    return size;
  }
}
