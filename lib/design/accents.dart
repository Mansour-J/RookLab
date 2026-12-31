import 'package:material_ui/material_ui.dart';

/// Colours that tell things apart at a glance. They say nothing about how good something is.
enum Accent {
  petrol(Color(0xFF1F5E5C), Color(0xFF8FD0C9)),
  amber(Color(0xFF8A5A00), Color(0xFFF0C26B)),
  blue(Color(0xFF2B5C9E), Color(0xFFA3C5F7)),
  plum(Color(0xFF7A4590), Color(0xFFDDB2EE)),
  green(Color(0xFF3B6B2B), Color(0xFFAAD694)),
  brick(Color(0xFF9B4022), Color(0xFFFFB59C));

  const Accent(this._light, this._dark);

  final Color _light;
  final Color _dark;

  Color of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.light ? _light : _dark;
}

/// An icon on a soft square of its own colour.
class AccentIcon extends StatelessWidget {
  const AccentIcon(IconData this._icon, {super.key, required this.accent, this.size = 44})
    : _drawing = null;

  /// With a drawing that takes its size and colour from the [IconTheme].
  const AccentIcon.drawn(Widget this._drawing, {super.key, required this.accent, this.size = 44})
    : _icon = null;

  final IconData? _icon;
  final Widget? _drawing;
  final Accent accent;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = accent.of(context);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.all(Radius.circular(size * 0.28)),
      ),
      child: Center(
        child: IconTheme(
          data: IconThemeData(size: size * 0.55, color: color),
          child: _drawing ?? Icon(_icon),
        ),
      ),
    );
  }
}
