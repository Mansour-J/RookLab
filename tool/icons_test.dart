// Draws the app icon of every platform from the logo in lib/design/brand_mark.dart.
//
//     flutter test tool/icons_test.dart
//
// Run it after changing the logo, and commit the result. This is a test only because that is the
// way to draw something without a device.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/design/brand_mark.dart';

const _background = Color(0xFF1F4A4A);
const _flask = Color(0xFFE9EFEC);
const _transparent = Color(0x00000000);

void main() {
  testWidgets('app icons', (tester) => tester.runAsync(_drawAll));
}

Future<void> _drawAll() async {
  const android = 'android/app/src/main/res';
  // The system cuts its own shape out of these. Only the inner 66 of 108 units are always visible.
  await _savePng(
    '$android/drawable-xxxhdpi/ic_launcher_foreground.png',
    await _draw(432, logo: 0.46),
  );
  await _savePng(
    '$android/drawable-xxxhdpi/ic_launcher_monochrome.png',
    // Only the transparency counts. The liquid is left out, as the system colours the rest.
    await _draw(432, logo: 0.46, liquid: null),
  );
  // Before Android 8 the icon is shown as it is.
  const densities = {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192};
  for (final MapEntry(key: density, value: size) in densities.entries) {
    await _savePng(
      '$android/mipmap-$density/ic_launcher.png',
      await _draw(size, logo: 0.62, tile: 0.92, radius: 0.18),
    );
  }

  const ios = 'ios/Runner/Assets.xcassets/AppIcon.appiconset';
  for (final MapEntry(key: file, value: size) in _appleIcons(ios).entries) {
    await _saveOpaquePng('$ios/$file', await _draw(size, logo: 0.68, tile: 1));
  }
  const macos = 'macos/Runner/Assets.xcassets/AppIcon.appiconset';
  for (final MapEntry(key: file, value: size) in _appleIcons(macos).entries) {
    await _savePng('$macos/$file', await _draw(size, logo: 0.56, tile: 0.805, radius: 0.225));
  }

  await _saveIco('windows/runner/resources/app_icon.ico', [
    for (final size in [16, 20, 24, 32, 40, 48, 64, 256])
      await _draw(size, logo: size <= 24 ? 0.86 : 0.74, tile: 1, radius: 0.18),
  ]);
}

/// The names and sizes of the pictures in an Xcode icon set.
Map<String, int> _appleIcons(String directory) {
  final contents = File('$directory/Contents.json').readAsStringSync();
  final images = (jsonDecode(contents) as Map<String, dynamic>)['images'] as List<dynamic>;
  return {
    for (final image in images.cast<Map<String, dynamic>>())
      image['filename'] as String:
          (double.parse((image['size'] as String).split('x').first) *
                  int.parse((image['scale'] as String).replaceAll('x', '')))
              .round(),
  };
}

/// Draws the logo on a tile, both centred. [logo] and [tile] are parts of [size], and [radius] is
/// part of the tile.
Future<ui.Image> _draw(
  int size, {
  required double logo,
  double tile = 0,
  double radius = 0,
  Color? liquid = BrandMarkPainter.amber,
}) {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final area = Offset.zero & Size.square(size.toDouble());

  final tileArea = Rect.fromCircle(center: area.center, radius: size * tile / 2);
  canvas.drawRRect(
    RRect.fromRectAndRadius(tileArea, Radius.circular(tileArea.width * radius)),
    Paint()..color = _background,
  );

  final logoArea = Rect.fromCircle(center: area.center, radius: size * logo / 2);
  canvas
    ..saveLayer(area, Paint())
    ..translate(logoArea.left, logoArea.top);
  BrandMarkPainter(
    flask: _flask,
    liquid: liquid ?? _transparent,
    liquidBlendMode: liquid == null ? BlendMode.clear : BlendMode.srcOver,
  ).paint(canvas, logoArea.size);
  canvas.restore();
  return recorder.endRecording().toImage(size, size);
}

Future<Uint8List> _bytes(ui.Image image, ui.ImageByteFormat format) async =>
    (await image.toByteData(format: format))!.buffer.asUint8List();

Future<void> _savePng(String path, ui.Image image) async => File(path)
  ..parent.createSync(recursive: true)
  ..writeAsBytesSync(await _bytes(image, ui.ImageByteFormat.png));

/// Writes a PNG without an alpha channel, which the App Store insists on and Flutter cannot do.
Future<void> _saveOpaquePng(String path, ui.Image image) async {
  final pixels = await _bytes(image, ui.ImageByteFormat.rawRgba);
  final ui.Image(:width, :height) = image;
  final rows = BytesBuilder();
  for (var y = 0; y < height; y++) {
    rows.addByte(0); // This row is not filtered.
    for (var i = y * width * 4; i < (y + 1) * width * 4; i += 4) {
      rows.add(Uint8List.sublistView(pixels, i, i + 3));
    }
  }

  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // Bits per channel.
    ..setUint8(9, 2); // Red, green and blue.
  File(path).writeAsBytesSync([
    ...[0x89, ...ascii.encode('PNG\r\n'), 0x1A, 0x0A],
    ..._pngChunk('IHDR', header.buffer.asUint8List()),
    ..._pngChunk('IDAT', ZLibCodec(level: 9).encode(rows.takeBytes())),
    ..._pngChunk('IEND', []),
  ]);
}

List<int> _pngChunk(String type, List<int> data) {
  final body = [...ascii.encode(type), ...data];
  var crc = 0xFFFFFFFF;
  for (final byte in body) {
    crc ^= byte;
    for (var bit = 0; bit < 8; bit++) {
      crc = crc.isOdd ? (crc >> 1) ^ 0xEDB88320 : crc >> 1;
    }
  }
  return [..._uint32(data.length), ...body, ..._uint32(crc ^ 0xFFFFFFFF)];
}

List<int> _uint32(int value) => (ByteData(4)..setUint32(0, value)).buffer.asUint8List();

/// Writes a Windows icon: a directory of pictures, followed by the pictures themselves as PNG.
Future<void> _saveIco(String path, List<ui.Image> images) async {
  final pictures = [for (final image in images) await _bytes(image, ui.ImageByteFormat.png)];
  final directory = ByteData(6 + 16 * images.length)
    ..setUint16(2, 1, Endian.little) // An icon, not a cursor.
    ..setUint16(4, images.length, Endian.little);
  var offset = directory.lengthInBytes;
  for (final (index, image) in images.indexed) {
    final entry = 6 + 16 * index;
    directory
      ..setUint8(entry, image.width % 256) // 0 stands for 256.
      ..setUint8(entry + 1, image.height % 256)
      ..setUint16(entry + 4, 1, Endian.little) // Colour planes.
      ..setUint16(entry + 6, 32, Endian.little) // Bits per pixel.
      ..setUint32(entry + 8, pictures[index].length, Endian.little)
      ..setUint32(entry + 12, offset, Endian.little);
    offset += pictures[index].length;
  }
  File(path).writeAsBytesSync([...directory.buffer.asUint8List(), ...pictures.expand((p) => p)]);
}
