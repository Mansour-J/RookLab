import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/app_colors.dart';

/// The light and dark themes.
///
/// The palette takes its petrol from the default board, so that the board looks at home in the app.
/// Surfaces are told apart by a slight difference in tone and by space, not by lines around them.
///
/// The typeface is Atkinson Hyperlegible Next, drawn to keep similar characters apart. Chess
/// notation is full of them: `Bb8`, `b8=B`, `O-O`.
abstract final class AppTheme {
  static const fontFamily = 'AtkinsonHyperlegibleNext';

  /// Has the chess pieces, which no two systems draw alike.
  static const _figurines = 'RookLabFigurines';

  /// Corner radius of cards and other surfaces.
  static const cardRadius = BorderRadius.all(Radius.circular(12));

  /// Corner radius of buttons and other controls.
  static const controlRadius = BorderRadius.all(Radius.circular(10));

  static ThemeData light([AppColors colors = AppColors.petrol]) =>
      _themeFor(colors.applyTo(_lightScheme));
  static ThemeData dark([AppColors colors = AppColors.petrol]) =>
      _themeFor(colors.applyTo(_darkScheme));
}

const _lightScheme = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF1F4A4A),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFCDE1DE),
  onPrimaryContainer: Color(0xFF10302F),
  secondary: Color(0xFF4B6664),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFD5E3E0),
  onSecondaryContainer: Color(0xFF17302F),
  tertiary: Color(0xFF7F5310),
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFF7E3BE),
  onTertiaryContainer: Color(0xFF3B2604),
  error: Color(0xFFB3261E),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFF9DEDC),
  onErrorContainer: Color(0xFF410E0B),
  surface: Color(0xFFF4F7F5),
  onSurface: Color(0xFF17201F),
  onSurfaceVariant: Color(0xFF4A5957),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFECF1EF),
  surfaceContainer: Color(0xFFE6ECEA),
  surfaceContainerHigh: Color(0xFFDFE7E4),
  surfaceContainerHighest: Color(0xFFD7E0DD),
  outline: Color(0xFF657472),
  outlineVariant: Color(0xFFCBD5D2),
  inverseSurface: Color(0xFF2A3433),
  onInverseSurface: Color(0xFFEDF2F0),
  inversePrimary: Color(0xFFA3D0CB),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
  surfaceTint: Color(0x00000000),
);

const _darkScheme = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFFA3D0CB),
  onPrimary: Color(0xFF0B2D2C),
  primaryContainer: Color(0xFF274C4B),
  onPrimaryContainer: Color(0xFFCDE8E4),
  secondary: Color(0xFFB2C9C6),
  onSecondary: Color(0xFF1C3433),
  secondaryContainer: Color(0xFF2B413F),
  onSecondaryContainer: Color(0xFFD3E6E3),
  tertiary: Color(0xFFE8C07A),
  onTertiary: Color(0xFF3F2A05),
  tertiaryContainer: Color(0xFF503A13),
  onTertiaryContainer: Color(0xFFFBE4B8),
  error: Color(0xFFF2B8B5),
  onError: Color(0xFF601410),
  errorContainer: Color(0xFF8C1D18),
  onErrorContainer: Color(0xFFF9DEDC),
  // Black, so that the pixels of an OLED screen are off.
  surface: Color(0xFF000000),
  onSurface: Color(0xFFE6ECEA),
  onSurfaceVariant: Color(0xFFA9B8B5),
  surfaceContainerLowest: Color(0xFF000000),
  surfaceContainerLow: Color(0xFF0E1313),
  surfaceContainer: Color(0xFF161D1C),
  surfaceContainerHigh: Color(0xFF202928),
  surfaceContainerHighest: Color(0xFF2B3635),
  outline: Color(0xFF7F8F8C),
  outlineVariant: Color(0xFF374442),
  inverseSurface: Color(0xFFE1E8E6),
  onInverseSurface: Color(0xFF27312F),
  inversePrimary: Color(0xFF1F4A4A),
  shadow: Color(0xFF000000),
  scrim: Color(0xFF000000),
  surfaceTint: Color(0x00000000),
);

ThemeData _themeFor(ColorScheme colors) {
  final base = ThemeData(
    colorScheme: colors,
    fontFamily: AppTheme.fontFamily,
    fontFamilyFallback: const [AppTheme._figurines],
  );
  final text = base.textTheme.copyWith(
    headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700),
    // The sizes only come when a widget asks for the theme. The titles of pages take this one before that.
    titleLarge: base.textTheme.titleLarge?.copyWith(fontSize: 22, fontWeight: FontWeight.w700),
    titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    titleSmall: base.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
    labelLarge: base.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
  );
  const controlShape = RoundedRectangleBorder(borderRadius: AppTheme.controlRadius);
  const buttonStyle = ButtonStyle(
    shape: WidgetStatePropertyAll(controlShape),
    minimumSize: WidgetStatePropertyAll(Size(64, 48)),
  );

  return base.copyWith(
    textTheme: text,
    appBarTheme: AppBarThemeData(
      backgroundColor: colors.surface,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(color: colors.onSurface),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      color: colors.brightness == Brightness.light
          ? colors.surfaceContainerLowest
          : colors.surfaceContainerLow,
      shape: const RoundedRectangleBorder(borderRadius: AppTheme.cardRadius),
    ),
    dialogTheme: const DialogThemeData(
      shape: RoundedRectangleBorder(borderRadius: AppTheme.cardRadius),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: colors.surfaceContainer,
      // Large text needs more than one line for what is below a field. Without this, it is cut off.
      helperMaxLines: 4,
      errorMaxLines: 4,
      border: const OutlineInputBorder(
        borderRadius: AppTheme.controlRadius,
        borderSide: BorderSide.none,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: colors.surfaceContainer,
      selectedColor: colors.primaryContainer,
      side: BorderSide.none,
      shape: controlShape,
      labelStyle: text.labelLarge?.copyWith(color: colors.onSurface),
    ),
    listTileTheme: const ListTileThemeData(contentPadding: EdgeInsets.symmetric(horizontal: 16)),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        shape: const WidgetStatePropertyAll(controlShape),
        side: WidgetStatePropertyAll(BorderSide(color: colors.outlineVariant)),
      ),
    ),
    textButtonTheme: const TextButtonThemeData(style: buttonStyle),
    dividerTheme: DividerThemeData(color: colors.outlineVariant, space: 1),
    filledButtonTheme: const FilledButtonThemeData(style: buttonStyle),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: buttonStyle.copyWith(
        side: const WidgetStatePropertyAll(BorderSide.none),
        backgroundColor: WidgetStatePropertyAll(colors.surfaceContainer),
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: buttonStyle.copyWith(
        side: const WidgetStatePropertyAll(BorderSide.none),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? colors.primaryContainer
              : colors.surfaceContainer,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? colors.onPrimaryContainer : colors.onSurface,
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: colors.surface,
      indicatorColor: colors.secondaryContainer,
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: colors.surface,
      indicatorColor: colors.secondaryContainer,
      selectedLabelTextStyle: text.labelLarge?.copyWith(color: colors.onSurface),
      unselectedLabelTextStyle: text.labelLarge?.copyWith(color: colors.onSurfaceVariant),
    ),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: controlShape,
    ),
  );
}
