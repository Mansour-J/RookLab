import 'package:material_ui/material_ui.dart';

extension Shades on ColorScheme {
  /// The main colour of the app, weaker for less of something. At 0 there is none of it.
  Color shade(double strength) => strength == 0
      ? surfaceContainerHighest
      : Color.alphaBlend(primary.withValues(alpha: strength), surface);
}
