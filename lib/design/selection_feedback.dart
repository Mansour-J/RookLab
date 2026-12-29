import 'package:material_ui/material_ui.dart';

/// Lets the controls below it tell that something was chosen, so that the user can feel it. The app
/// says how.
class SelectionFeedback extends InheritedWidget {
  const SelectionFeedback({super.key, required this.onSelected, required super.child});

  final VoidCallback onSelected;

  static void give(BuildContext context) =>
      context.getInheritedWidgetOfExactType<SelectionFeedback>()?.onSelected();

  @override
  bool updateShouldNotify(SelectionFeedback oldWidget) => false;
}

/// A switch that can be felt, with what it is for.
class SwitchTile extends StatelessWidget {
  const SwitchTile({
    super.key,
    required this.title,
    this.subtitle,
    this.secondary,
    this.contentPadding,
    required this.value,
    required this.onChanged,
  });

  final Widget title;
  final Widget? subtitle;

  /// In front of the text.
  final Widget? secondary;

  final EdgeInsetsGeometry? contentPadding;
  final bool value;

  /// Null if it cannot be changed at the moment.
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    title: title,
    subtitle: subtitle,
    secondary: secondary,
    contentPadding: contentPadding,
    value: value,
    onChanged: switch (onChanged) {
      null => null,
      final onChanged => (isOn) {
        onChanged(isOn);
        SelectionFeedback.give(context);
      },
    },
  );
}
