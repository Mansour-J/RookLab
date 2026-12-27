import 'package:material_ui/material_ui.dart';

/// The colours that the app can have.
///
/// Each is the petrol of the default theme with another hue. How light every colour is stays the same,
/// and so does the contrast between any two of them. Two of them also have backgrounds of their own:
/// slate is dark without being black, and paper looks like the page of a book.
enum AppColors {
  petrol(null),
  blue(216),
  violet(268),
  green(132),
  brown(24),
  slate(212, saturation: 0.45, dark: _slate),
  paper(30, light: _paper, dark: _oldPaper);

  const AppColors(this._hue, {this.saturation = 1, this.light, this.dark});

  /// In degrees around the colour wheel.
  final double? _hue;

  /// How colourful it is, compared to petrol.
  final double saturation;

  /// The backgrounds in the light and the dark theme, if they are not those of petrol in another hue.
  final Backgrounds? light;
  final Backgrounds? dark;

  Color apply(Color color) {
    final hue = _hue;
    if (hue == null) return color;
    final hsl = HSLColor.fromColor(color);
    // Black, white and grey have none.
    if (hsl.saturation == 0) return color;
    final target = color.computeLuminance();
    final hued = hsl.withHue(hue).withSaturation(hsl.saturation * saturation);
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
  ColorScheme applyTo(ColorScheme colors) {
    if (this == petrol) return colors;
    final backgrounds = colors.brightness == Brightness.light ? light : dark;
    final hued = _applyHueTo(colors);
    return backgrounds == null
        ? hued
        : hued.copyWith(
            surface: backgrounds.surface,
            surfaceContainerLowest: backgrounds.lowest,
            surfaceContainerLow: backgrounds.low,
            surfaceContainer: backgrounds.container,
            surfaceContainerHigh: backgrounds.high,
            surfaceContainerHighest: backgrounds.highest,
          );
  }

  ColorScheme _applyHueTo(ColorScheme colors) => colors.copyWith(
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

/// What everything else stands on, from the page to what is raised most.
typedef Backgrounds = ({
  Color surface,
  Color lowest,
  Color low,
  Color container,
  Color high,
  Color highest,
});

const _slate = (
  surface: Color(0xFF181D22),
  lowest: Color(0xFF13171B),
  low: Color(0xFF1E242A),
  container: Color(0xFF242B32),
  high: Color(0xFF2B333B),
  highest: Color(0xFF333C45),
);

const _paper = (
  surface: Color(0xFFFAF4E6),
  lowest: Color(0xFFFFFCF4),
  low: Color(0xFFF5EDDC),
  container: Color(0xFFF0E7D3),
  high: Color(0xFFEBE0C9),
  highest: Color(0xFFE6DAC0),
);

const _oldPaper = (
  surface: Color(0xFF1A1612),
  lowest: Color(0xFF14110E),
  low: Color(0xFF211C17),
  container: Color(0xFF28221C),
  high: Color(0xFF302922),
  highest: Color(0xFF393129),
);
