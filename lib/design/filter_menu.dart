import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/selection_feedback.dart';

/// A button with a menu, to show only a part of something.
class FilterMenu<T> extends StatelessWidget {
  const FilterMenu({
    super.key,
    required this.label,
    required this.values,
    required this.selected,
    required this.onSelected,
  });

  /// For when everything is shown.
  final String label;

  final Map<T, String> values;
  final T? selected;
  final ValueChanged<T?> onSelected;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final (value, text) in [
        (null, label),
        for (final MapEntry(:key, :value) in values.entries) (key, value),
      ])
        AsButton(
          isSelected: value == selected,
          child: MenuItemButton(
            onPressed: () {
              onSelected(value);
              SelectionFeedback.give(context);
            },
            trailingIcon: value == selected ? const Icon(Icons.check) : null,
            child: Text(text),
          ),
        ),
    ],
    builder: (context, menu, _) => FilterChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(values[selected] ?? label)),
          const Icon(Icons.arrow_drop_down, size: 18),
        ],
      ),
      selected: selected != null,
      showCheckmark: false,
      onSelected: (_) => menu.isOpen ? menu.close() : menu.open(),
    ),
  );
}
