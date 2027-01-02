import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// A picture as plain pixels, so that it can go to another isolate.
final class Picture {
  Picture({required this.width, required this.height, required this.pixels})
    : assert(pixels.length == width * height * 4, 'Four bytes for each pixel');

  final int width;
  final int height;

  /// Red, green, blue and opacity of each pixel, row by row from the top left.
  final Uint8List pixels;

  /// Nothing smaller than this is lost on a board, and photos have many times as many pixels.
  static const longestSide = 2048;

  /// Reads a file such as PNG, JPEG, WebP, GIF or BMP, the right way up. Null if it is none of these, or damaged. A
  /// larger picture is made smaller, so that no side is longer than [longest].
  static Future<Picture?> read(Uint8List file, {int longest = longestSide}) async {
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    ui.Image? image;
    try {
      buffer = await ui.ImmutableBuffer.fromUint8List(file);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      final scale = math.min(1, longest / math.max(descriptor.width, descriptor.height));
      codec = await descriptor.instantiateCodec(
        targetWidth: math.max(1, (descriptor.width * scale).round()),
        targetHeight: math.max(1, (descriptor.height * scale).round()),
      );
      image = (await codec.getNextFrame()).image;
      final bytes = await image.toByteData();
      if (bytes == null) return null;
      return Picture(
        width: image.width,
        height: image.height,
        pixels: bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
      );
    } on Exception {
      return null;
    } finally {
      image?.dispose();
      codec?.dispose();
      descriptor?.dispose();
      buffer?.dispose();
    }
  }
}
