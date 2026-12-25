import 'package:material_ui/material_ui.dart';

/// The colours that the app can have.
///
/// Each is the petrol of the default theme with another hue. How light every colour is stays the same,
/// and so does the contrast between any two of them.
enum AppColors {
  petrol(null),
  blue(216),
  violet(268),
  green(132),
  brown(24);

  const AppColors(this._hue);

  /// In degrees around the colour wheel.
  final double? _hue;

  Color apply(Color color) {
    final hue = _hue;
    if (hue == null) return color;
    final hsl = HSLColor.fromColor(color);
    // Black, white and grey have none.
    if (hsl.saturation == 0) return color;
    final target = color.computeLuminance();
    final hued = hsl.withHue(hue);
    var low = 0.0;
    var high = 1.0;
    for (var step = 0; step < 16; step++) {
      final middle = (low + high) / 2;
      hued.withLightness(middle).toColor().computeLuminance() < target
          ? low = middle
          : high = middle;
    }
    return hued.withLightness((low + high) / 2).toColor();
  }

  /// Leaves amber and red alone. They mean something.
  ColorScheme applyTo(ColorScheme colors) => this == petrol
      ? colors
      : colors.copyWith(
          primary: apply(colors.primary),
          onPrimary: apply(colors.onPrimary),
          primaryContainer: apply(colors.primaryContainer),
          onPrimaryContainer: apply(colors.onPrimaryContainer),
          secondary: apply(colors.secondary),
          onSecondary: apply(colors.onSecondary),
          secondaryContainer: apply(colors.secondaryContainer),
          onSecondaryContainer: apply(colors.onSecondaryContainer),
          surface: apply(colors.surface),
          onSurface: apply(colors.onSurface),
          onSurfaceVariant: apply(colors.onSurfaceVariant),
          surfaceContainerLowest: apply(colors.surfaceContainerLowest),
          surfaceContainerLow: apply(colors.surfaceContainerLow),
          surfaceContainer: apply(colors.surfaceContainer),
          surfaceContainerHigh: apply(colors.surfaceContainerHigh),
          surfaceContainerHighest: apply(colors.surfaceContainerHighest),
          outline: apply(colors.outline),
          outlineVariant: apply(colors.outlineVariant),
          inverseSurface: apply(colors.inverseSurface),
          onInverseSurface: apply(colors.onInverseSurface),
          inversePrimary: apply(colors.inversePrimary),
        );
}
