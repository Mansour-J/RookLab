import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chessboard/board_design.dart';

import '../support/contrast.dart';

/// How different two colours look: about 2 is just visible, and 100 is black next to white.
///
/// This is the distance in the Lab colour space (CIE 1976).
double _difference(Color a, Color b) {
  final (l1, a1, b1) = _lab(a);
  final (l2, a2, b2) = _lab(b);
  return math.sqrt(math.pow(l1 - l2, 2) + math.pow(a1 - a2, 2) + math.pow(b1 - b2, 2));
}

(double, double, double) _lab(Color color) {
  double linear(double c) =>
      c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4) as double;
  double f(double t) => t > 0.008856 ? math.pow(t, 1 / 3) as double : 7.787 * t + 16 / 116;
  final (r, g, b) = (linear(color.r), linear(color.g), linear(color.b));
  final x = f((0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.9505);
  final y = f(0.2126 * r + 0.7152 * g + 0.0722 * b);
  final z = f((0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.089);
  return (116 * y - 16, 500 * (x - y), 200 * (y - z));
}

void main() {
  test('every board has a name of its own, and its pictures are there', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const all = BoardDesign.values;
    expect({for (final design in all) design.name}, hasLength(all.length));
    expect({for (final design in all) design.group}, BoardGroup.values.toSet());
    for (final design in all) {
      expect(identical(design.scheme, design.scheme), isTrue);
      for (final asset in {...design.squareImages, ...design.borderImages}) {
        await expectLater(rootBundle.load(asset), completes, reason: asset);
      }
    }
  });

  // The boards of others look the way that they were made.
  for (final colors in BoardDesign.own) {
    group(colors.name, () {
      final squares = [colors.light, colors.dark];

      test('the coordinates can be read', () {
        // They have the colour of the other squares.
        expect(contrast(colors.light, colors.dark), greaterThan(3));
      });

      test('marked squares stand out', () {
        final scheme = colors.scheme;
        for (final square in squares) {
          for (final mark in [scheme.lastMove.solidColor!, scheme.selected.solidColor!]) {
            final marked = Color.alphaBlend(mark, square);
            for (final other in squares) {
              expect(_difference(marked, other), greaterThan(15), reason: '$marked and $other');
            }
          }
          final target = Color.alphaBlend(scheme.validMoves, square);
          expect(_difference(target, square), greaterThan(10));
        }
      });

      test('pieces stand out', () {
        expect(contrast(colors.dark, const Color(0xFFFFFFFF)), greaterThan(3));
        expect(contrast(colors.dark, const Color(0xFF000000)), greaterThan(4.5));
      });

      test('chessground gets the same object every time', () {
        // It compares these to see whether it has to draw the board again.
        expect(identical(colors.scheme, colors.scheme), isTrue);
      });
    });
  }
}
