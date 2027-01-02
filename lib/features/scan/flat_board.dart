import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:rooklab/scanner/picture.dart';

/// What can be painted of a [picture].
Future<ui.Image> imageOf(Picture picture) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(picture.pixels);
  final descriptor = ui.ImageDescriptor.raw(
    buffer,
    width: picture.width,
    height: picture.height,
    pixelFormat: ui.PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  descriptor.dispose();
  buffer.dispose();
  return image;
}

/// Takes the corners of a square with sides of [side] to the [corners] of a board in a picture, which can be seen from
/// any angle. Both begin at the top left and go around clockwise.
Matrix4 toCorners(List<Offset> corners, double side) {
  final [a, b, c, d] = corners;
  final sum = a - b + c - d;
  final right = b - c;
  final bottom = d - c;
  final size = right.dx * bottom.dy - bottom.dx * right.dy;
  // Three corners in a line are no board. Then it is taken as if seen from above.
  final (g, h) = size.abs() < 1e-6
      ? (0.0, 0.0)
      : (
          (sum.dx * bottom.dy - bottom.dx * sum.dy) / size,
          (right.dx * sum.dy - sum.dx * right.dy) / size,
        );
  return Matrix4(
    (b.dx - a.dx + g * b.dx) / side,
    (b.dy - a.dy + g * b.dy) / side,
    0,
    g / side, //
    (d.dx - a.dx + h * d.dx) / side,
    (d.dy - a.dy + h * d.dy) / side,
    0,
    h / side, //
    0,
    0,
    1,
    0, //
    a.dx,
    a.dy,
    0,
    1,
  );
}

/// How much around a board can be seen too, as a part of its side: the coordinates are often there.
const _margin = 0.06;

/// Where the board is in a flat picture with sides of [side].
Rect boardIn(double side) {
  final board = side / (1 + 2 * _margin);
  return Rect.fromLTWH(board * _margin, board * _margin, board, board);
}

/// The board at the [corners] of a picture, as if seen from above, in a square with sides of [side].
void paintFlat(Canvas canvas, ui.Image image, List<Offset> corners, double side) {
  final board = boardIn(side);
  canvas
    ..save()
    ..clipRect(Offset.zero & Size.square(side))
    ..translate(board.left, board.top)
    ..transform(Matrix4.inverted(toCorners(corners, board.width)).storage)
    ..drawImage(image, Offset.zero, Paint()..filterQuality = FilterQuality.medium)
    ..restore();
}

/// The part of a picture with the [corners], as a picture of its own.
Future<Picture> flatten(ui.Image image, List<Offset> corners) async {
  final longest = [for (var i = 0; i < 4; i++) (corners[i] - corners[(i + 1) % 4]).distance]
      .reduce(math.max);
  final side = longest.clamp(400, 1024).round();
  final recorder = ui.PictureRecorder();
  paintFlat(Canvas(recorder), image, corners, side.toDouble());
  final recording = recorder.endRecording();
  final flat = await recording.toImage(side, side);
  final bytes = (await flat.toByteData())!;
  flat.dispose();
  recording.dispose();
  return Picture(
    width: side,
    height: side,
    pixels: bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
  );
}

/// Where in the picture something is that was found at some [places] of what [flatten] made of it, [side] pixels wide.
List<Offset> unflatten(List<Offset> places, List<Offset> corners, int side) {
  final board = boardIn(side.toDouble());
  final matrix = toCorners(corners, board.width);
  return [for (final it in places) MatrixUtils.transformPoint(matrix, it - board.topLeft)];
}
