import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/design/app_colors.dart';
import 'package:rooklab/design/theme.dart';

import '../support/contrast.dart';

void main() {
  test('the dark theme is black', () {
    expect(AppTheme.dark().scaffoldBackgroundColor, const Color(0xFF000000));
    expect(AppTheme.dark().navigationBarTheme.backgroundColor, const Color(0xFF000000));
  });

  test('the title of a page is larger than the headings below it', () {
    for (final theme in [AppTheme.light(), AppTheme.dark()]) {
      expect(theme.appBarTheme.titleTextStyle?.fontSize, 22);
    }
  });

  for (final (name, theme) in [
    for (final colors in AppColors.values) ...[
      ('light ${colors.name}', AppTheme.light(colors)),
      ('dark ${colors.name}', AppTheme.dark(colors)),
    ],
  ]) {
    final colors = theme.colorScheme;

    test('text has enough contrast in the $name theme', () {
      final surfaces = {
        'surface': colors.surface,
        'surfaceContainerLowest': colors.surfaceContainerLowest,
        'surfaceContainerLow': colors.surfaceContainerLow,
        'surfaceContainer': colors.surfaceContainer,
        'surfaceContainerHigh': colors.surfaceContainerHigh,
        'surfaceContainerHighest': colors.surfaceContainerHighest,
      };
      for (final MapEntry(key: surface, value: background) in surfaces.entries) {
        for (final (text, color) in [
          ('onSurface', colors.onSurface),
          ('onSurfaceVariant', colors.onSurfaceVariant),
          ('primary', colors.primary),
          ('tertiary', colors.tertiary),
          ('error', colors.error),
        ]) {
          expect(contrast(color, background), greaterThan(4.5), reason: '$text on $surface');
        }
        expect(contrast(colors.outline, background), greaterThan(3), reason: 'outline, $surface');
      }
      for (final (pair, color, background) in [
        ('primary', colors.onPrimary, colors.primary),
        ('primaryContainer', colors.onPrimaryContainer, colors.primaryContainer),
        ('secondary', colors.onSecondary, colors.secondary),
        ('secondaryContainer', colors.onSecondaryContainer, colors.secondaryContainer),
        ('tertiary', colors.onTertiary, colors.tertiary),
        ('tertiaryContainer', colors.onTertiaryContainer, colors.tertiaryContainer),
        ('error', colors.onError, colors.error),
        ('errorContainer', colors.onErrorContainer, colors.errorContainer),
        ('inverseSurface', colors.onInverseSurface, colors.inverseSurface),
        ('inversePrimary', colors.inversePrimary, colors.inverseSurface),
      ]) {
        expect(contrast(color, background), greaterThan(4.5), reason: 'text on $pair');
      }
    });
  }
}
