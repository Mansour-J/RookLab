import 'dart:math' as math;
import 'dart:ui';

/// The contrast ratio as defined by WCAG 2, from 1 to 21.
double contrast(Color a, Color b) {
  final (first, second) = (a.computeLuminance(), b.computeLuminance());
  return (math.max(first, second) + 0.05) / (math.min(first, second) + 0.05);
}
