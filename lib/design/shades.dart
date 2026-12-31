import 'package:material_ui/material_ui.dart';

extension Shades on ColorScheme {
  /// The main colour of the app, weaker for less of something. At 0 there is none of it.
  Color shade(double strength) => Color.lerp(surfaceContainerHighest, primary, strength)!;
}
