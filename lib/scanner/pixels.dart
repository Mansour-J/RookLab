import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Offset;

import 'package:rooklab/scanner/network.dart';
import 'package:rooklab/scanner/picture.dart';

// What the networks get to see of a picture. `tool/scanner/samples.py` makes the same of the pictures that they learn
// from, so nothing here may change without training them again.

/// A picture on white paper, from which the networks get what they look at.
final class Pixels {
  Pixels(Picture picture) : this._(picture.width, picture.height, _opaque(picture.pixels));

  Pixels._(this.width, this.height, this._colours);

  final int width;
  final int height;

  /// Four bytes for each pixel, of which the last means nothing.
  final Uint8List _colours;

  /// The same picture with half, a quarter and so on of the pixels in both directions.
  final _smaller = <int, Pixels>{};

  static Uint8List _opaque(Uint8List pixels) {
    Uint8List? result;
    for (var i = 3; i < pixels.length; i += 4) {
      if (pixels[i] == 255) continue;
      result ??= Uint8List.fromList(pixels);
      // The colours have been multiplied with the opacity already.
      for (var colour = i - 3; colour < i; colour++) {
        result[colour] = math.min(255, pixels[colour] + 255 - pixels[i]);
      }
    }
    return result ?? pixels;
  }

  /// The whole picture, no longer than [longest], in the top left of a grid whose sides are multiples of [multiple].
  Grid whole({required int longest, required int multiple}) {
    final scale = math.min(1, longest / math.max(width, height));
    final columns = math.max(1, (width * scale).round());
    final rows = math.max(1, (height * scale).round());
    final gridWidth = (columns / multiple).ceil() * multiple;
    final gridHeight = (rows / multiple).ceil() * multiple;
    final result = Float32x4List(gridWidth * gridHeight);
    final across = _ranges(width, columns), down = _ranges(height, rows);
    for (var row = 0; row < rows; row++) {
      for (var column = 0; column < columns; column++) {
        result[row * gridWidth + column] = _mean(
          across[column],
          down[row],
          across[column + 1],
          down[row + 1],
        );
      }
    }
    return Grid(gridWidth, gridHeight, 1, result);
  }

  /// Where the pixels begin that become one, for each of [count] out of [length].
  static List<int> _ranges(int length, int count) => [
    for (var i = 0; i <= count; i++) (i * length / count + 0.5).floor().clamp(0, length),
  ];

  Float32x4 _mean(int left, int top, int right, int bottom) {
    var red = 0, green = 0, blue = 0;
    for (var y = top; y < bottom; y++) {
      for (var i = (y * width + left) * 4; i < (y * width + right) * 4; i += 4) {
        red += _colours[i];
        green += _colours[i + 1];
        blue += _colours[i + 2];
      }
    }
    final count = (right - left) * (bottom - top);
    return Float32x4(red / count, green / count, blue / count, 0);
  }

  Pixels _halved(int times) => times == 0
      ? this
      : _smaller.putIfAbsent(times, () {
          final size = 1 << times;
          final columns = (width / size).ceil(), rows = (height / size).ceil();
          final result = Uint8List(columns * rows * 4);
          for (var row = 0; row < rows; row++) {
            for (var column = 0; column < columns; column++) {
              final left = column * size, top = row * size;
              final mean = _mean(
                left,
                top,
                math.min(width, left + size),
                math.min(height, top + size),
              );
              final target = (row * columns + column) * 4;
              result[target] = mean.x.round();
              result[target + 1] = mean.y.round();
              result[target + 2] = mean.z.round();
            }
          }
          return Pixels._(columns, rows, result);
        });

  /// A board as if it was seen from straight above, with [square] pixels for each square, and one more square on each
  /// side.
  Grid straightened(List<Offset> corners, {required int square}) {
    final side =
        [for (var i = 0; i < 4; i++) (corners[i] - corners[(i + 1) % 4]).distance]
            .reduce((a, b) => a + b) /
        4;
    final halvings = math.max(0, (math.log(side / (8 * square)) / math.ln2).round());
    final from = _halved(halvings);
    final view = View([for (final corner in corners) corner / (1 << halvings).toDouble()]);
    final size = 10 * square;
    final result = Float32x4List(size * size);
    for (var y = 0; y < size; y++) {
      for (var x = 0; x < size; x++) {
        final place = view.at((x + 0.5) / square - 1, (y + 0.5) / square - 1);
        result[y * size + x] = from._at(place.dx, place.dy);
      }
    }
    return Grid(size, size, 1, result);
  }

  static final _outside = Float32x4(128, 128, 128, 0);

  /// The colour between the four pixels that are nearest.
  Float32x4 _at(double x, double y) {
    // Written so that it is also true for what is not a number.
    if (!(x >= 0 && y >= 0 && x < width && y < height)) return _outside;
    final left = (x - 0.5).floor(), top = (y - 0.5).floor();
    final a = x - 0.5 - left, b = y - 0.5 - top;
    final row0 = math.max(0, top) * width, row1 = math.min(height - 1, top + 1) * width;
    final column0 = math.max(0, left), column1 = math.min(width - 1, left + 1);
    return (_pixel(row0 + column0).scale(1 - a) + _pixel(row0 + column1).scale(a)).scale(1 - b) +
        (_pixel(row1 + column0).scale(1 - a) + _pixel(row1 + column1).scale(a)).scale(b);
  }

  Float32x4 _pixel(int index) => Float32x4(
    _colours[4 * index].toDouble(),
    _colours[4 * index + 1].toDouble(),
    _colours[4 * index + 2].toDouble(),
    0,
  );
}

/// How a board with these corners looks in a picture that was perhaps taken at an angle.
final class View {
  factory View(List<Offset> corners) {
    final [p0, p1, p2, p3] = corners;
    // How far it is from being a parallelogram, which only happens if one side is farther away.
    final rest = p0 - p1 + p2 - p3;
    final right = p1 - p2, down = p3 - p2;
    final size = right.dx * down.dy - down.dx * right.dy;
    final g = size == 0 ? 0.0 : (rest.dx * down.dy - down.dx * rest.dy) / size;
    final h = size == 0 ? 0.0 : (right.dx * rest.dy - rest.dx * right.dy) / size;
    return View._(p0, p1 - p0 + p1 * g, p3 - p0 + p3 * h, g, h);
  }

  View._(this._start, this._across, this._down, this._g, this._h);

  final Offset _start;
  final Offset _across;
  final Offset _down;
  final double _g;
  final double _h;

  /// Where a place on the board is in the picture. It is counted in squares from the top left corner.
  Offset at(double x, double y) {
    final u = x / 8, v = y / 8;
    return (_start + _across * u + _down * v) / (_g * u + _h * v + 1);
  }
}
