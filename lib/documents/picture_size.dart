import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Size;

/// More pixels than this take too much memory to unpack. A small file can claim to have any number of them.
const _maxPixels = 60 * 1000 * 1000;

/// How many pixels a picture has, from the start of its file. So one can leave room for it before it is there. Null if
/// it is no picture that can be shown, or a monster.
Size? sizeOfPicture(Uint8List file) {
  final data = ByteData.sublistView(file);
  final Size? size;
  try {
    size = switch (file) {
      [0x89, 0x50, 0x4E, 0x47, ...] => _size(data.getUint32(16), data.getUint32(20)),
      [0x47, 0x49, 0x46, 0x38, ...] => _size(
        data.getUint16(6, Endian.little),
        data.getUint16(8, Endian.little),
      ),
      [0x42, 0x4D, ...] => _size(
        data.getInt32(18, Endian.little).abs(),
        data.getInt32(22, Endian.little).abs(),
      ),
      [0x52, 0x49, 0x46, 0x46, _, _, _, _, 0x57, 0x45, 0x42, 0x50, ...] => _sizeOfWebP(data),
      [0xFF, 0xD8, ...] => _sizeOfJpeg(data),
      _ => null,
    };
  } on RangeError {
    return null;
  }
  return size == null || size.isEmpty || size.width * size.height > _maxPixels ? null : size;
}

Size _size(int width, int height) => Size(width.toDouble(), height.toDouble());

Size? _sizeOfWebP(ByteData data) => switch (data.getUint32(12)) {
  // "VP8 ", "VP8L" and "VP8X"
  0x56503820 => _size(
    data.getUint16(26, Endian.little) & 0x3FFF,
    data.getUint16(28, Endian.little) & 0x3FFF,
  ),
  0x5650384C => () {
    final bits = data.getUint32(21, Endian.little);
    return _size((bits & 0x3FFF) + 1, (bits >> 14 & 0x3FFF) + 1);
  }(),
  0x56503858 => _size(
    (data.getUint32(24, Endian.little) & 0xFFFFFF) + 1,
    (data.getUint32(26, Endian.little) >> 8) + 1,
  ),
  _ => null,
};

Size? _sizeOfJpeg(ByteData data) {
  var at = 2;
  // How it is turned, as cameras write it. From 5 on, it lies on its side.
  var orientation = 1;
  while (true) {
    if (data.getUint8(at) != 0xFF) return null;
    final marker = data.getUint8(at + 1);
    // Any number of these may stand between the parts.
    if (marker == 0xFF) {
      at++;
      continue;
    }
    final length = data.getUint16(at + 2);
    final isFrame = marker >= 0xC0 && marker <= 0xCF && ![0xC4, 0xC8, 0xCC].contains(marker);
    if (isFrame) {
      final size = _size(data.getUint16(at + 7), data.getUint16(at + 5));
      return orientation < 5 ? size : size.flipped;
    }
    if (marker == 0xE1) orientation = _orientation(data, at + 4, length) ?? orientation;
    at += 2 + math.max(2, length);
  }
}

/// Reads the orientation from Exif data.
int? _orientation(ByteData data, int start, int length) {
  if (length < 22 || data.getUint32(start) != 0x45786966) return null;
  final tiff = start + 6;
  final order = data.getUint16(tiff) == 0x4949 ? Endian.little : Endian.big;
  final entries = tiff + data.getUint32(tiff + 4, order);
  for (var i = 0; i < data.getUint16(entries, order); i++) {
    final entry = entries + 2 + i * 12;
    if (data.getUint16(entry, order) == 0x0112) return data.getUint16(entry + 8, order);
  }
  return null;
}
