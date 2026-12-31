import 'package:material_ui/material_ui.dart';

/// A choice from many steps, from little to much. It counts when the slider is let go, because something may have to
/// start again then, such as the engine.
class StepSlider<T> extends StatefulWidget {
  const StepSlider({
    super.key,
    required this.steps,
    required this.selected,
    required this.labelOf,
    required this.titleOf,
    required this.onSelected,
  });

  final List<T> steps;
  final T selected;

  /// What a screen reader says about a step.
  final String Function(T step) labelOf;

  /// What is above the slider while it is at a step.
  final Widget Function(T step) titleOf;

  /// Null if there is nothing to choose at the moment.
  final ValueChanged<T>? onSelected;

  @override
  State<StepSlider<T>> createState() => _StepSliderState<T>();
}

class _StepSliderState<T> extends State<StepSlider<T>> {
  /// Where the slider is while it moves.
  int? _index;

  @override
  Widget build(BuildContext context) {
    final StepSlider(:steps, :selected, :labelOf, :titleOf, :onSelected) = widget;
    // What was chosen may be more than there is by now.
    final chosen = steps.contains(selected) ? steps.indexOf(selected) : steps.length - 1;
    final index = _index ?? chosen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        titleOf(steps[index]),
        Slider(
          value: index.toDouble(),
          max: steps.length - 1,
          divisions: steps.length - 1,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          semanticFormatterCallback: (index) => labelOf(steps[index.round()]),
          onChanged: onSelected == null ? null : (index) => setState(() => _index = index.round()),
          onChangeEnd: (index) {
            setState(() => _index = null);
            onSelected?.call(steps[index.round()]);
          },
        ),
      ],
    );
  }
}
