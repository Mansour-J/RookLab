import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_style.dart';
import 'package:rooklab/design/theme.dart';

/// The contrast ratio as defined by WCAG 2, from 1 to 21.
double _contrast(Color a, Color b) {
  final (first, second) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(first, second) + 0.05) / (math.min(first, second) + 0.05);
}

void main() {
  for (final (name, theme) in [('light', AppTheme.light), ('dark', AppTheme.dark)]) {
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
          expect(_contrast(color, background), greaterThan(4.5), reason: '$text on $surface');
        }
        expect(_contrast(colors.outline, background), greaterThan(3), reason: 'outline, $surface');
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
        expect(_contrast(color, background), greaterThan(4.5), reason: 'text on $pair');
      }
    });
  }

  test('the squares of the board are easy to tell apart', () {
    final colors = BoardStyle.colors;
    expect(_contrast(colors.lightSquare, colors.darkSquare), greaterThan(3));
  });
}
