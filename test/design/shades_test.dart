import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/design/app_colors.dart';
import 'package:rooklab/design/shades.dart';
import 'package:rooklab/design/theme.dart';

void main() {
  for (final colors in AppColors.values) {
    for (final (name, theme) in [
      ('light', AppTheme.light(colors)),
      ('dark', AppTheme.dark(colors)),
    ]) {
      test('${colors.name}, $name: each shade can be told from the one before', () {
        for (final strengths in [
          [0.0, 0.35, 0.65, 1.0],
          [0.0, 0.3, 0.5, 0.75, 1.0],
        ]) {
          final light = [
            for (final strength in strengths)
              theme.colorScheme.shade(strength).computeLuminance() + 0.05,
          ];
          for (var i = 1; i < light.length; i++) {
            final (one, other) = (light[i - 1], light[i]);
            expect(one > other ? one / other : other / one, greaterThan(1.25));
          }
        }
      });
    }
  }
}
