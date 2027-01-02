import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';

typedef StudyMenuItem = ({IconData? icon, String label, VoidCallback onPressed});

/// A button that opens a menu.
class StudyMenu extends StatelessWidget {
  const StudyMenu({
    super.key,
    required this.icon,
    required this.label,
    this.hasLabel = false,
    required this.items,
  });

  final IconData icon;
  final String label;

  /// Whether the button says what it is for.
  final bool hasLabel;
  final List<StudyMenuItem> items;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final (:icon, :label, :onPressed) in items)
        AsButton(
          child: MenuItemButton(
            onPressed: onPressed,
            leadingIcon: Icon(icon),
            child: Padding(padding: const EdgeInsetsDirectional.only(end: 12), child: Text(label)),
          ),
        ),
    ],
    builder: (context, menu, _) {
      void toggle() => menu.isOpen ? menu.close() : menu.open();
      return hasLabel
          ? TextButton.icon(onPressed: toggle, icon: Icon(icon), label: Text(label))
          : IconButton(onPressed: toggle, tooltip: label, icon: Icon(icon));
    },
  );
}
