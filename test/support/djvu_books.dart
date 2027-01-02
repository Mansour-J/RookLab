import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:rooklab/documents/djvu/jb2.dart';
import 'package:rooklab/documents/djvu/zp_decoder.dart';

/// A DjVu file with one page, made of the [chunks] of [djvuPage].
Uint8List makeDjvu(List<Uint8List> chunks) => _join([
  'AT&T'.codeUnits,
  djvuChunk('FORM', _join(['DJVU'.codeUnits, ...chunks])),
]);

/// A DjVu file with several parts. Those without an `INFO` chunk are for the others to share. [outline] is for the
/// contents of the book, see [djvuOutline].
Uint8List makeDjvuBook(
  List<({String id, List<Uint8List> chunks})> parts, {
  Uint8List? outline,
  bool isBundled = true,
}) {
  final forms = [
    for (final part in parts)
      djvuChunk(
        'FORM',
        _join([(_isPage(part.chunks) ? 'DJVU' : 'DJVI').codeUnits, ...part.chunks]),
      ),
  ];
  Uint8List directory(List<int> places) => djvuChunk(
    'DIRM',
    _join([
      [isBundled ? 0x81 : 1, ..._number(parts.length, 2)],
      if (isBundled)
        for (final place in places) _number(place, 4),
      packBzz([
        for (final form in forms) ..._number(form.length, 3),
        for (final part in parts) _isPage(part.chunks) ? 1 : 0,
        for (final part in parts) ...[...utf8.encode(part.id), 0],
      ]),
    ]),
  );
  final places = List.filled(parts.length, 0);
  var at = 16 + directory(places).length + (outline?.length ?? 0);
  for (final (i, form) in forms.indexed) {
    places[i] = at;
    at += form.length;
  }
  return _join([
    'AT&T'.codeUnits,
    djvuChunk('FORM', _join(['DJVM'.codeUnits, directory(places), ?outline, ...forms])),
  ]);
}

bool _isPage(List<Uint8List> chunks) => String.fromCharCodes(chunks.first.take(4)) == 'INFO';

Uint8List djvuChunk(String name, List<int> data) => _join([
  name.codeUnits,
  _number(data.length, 4),
  data,
  // Everything begins at an even place.
  if (data.length.isOdd) [0],
]);

Uint8List _join(List<List<int>> parts) => Uint8List.fromList([for (final part in parts) ...part]);

List<int> _number(int value, int bytes) => [
  for (var i = bytes - 1; i >= 0; i--) value >> i * 8 & 0xFF,
];

/// The first chunk of a page. [turned] is 1 for none, 6 for a quarter to the left, 2 for a half, and 5 for a quarter to
/// the right.
Uint8List djvuInfo(int width, int height, {int dotsPerInch = 100, int turned = 1}) =>
    djvuChunk('INFO', [
      ..._number(width, 2),
      ..._number(height, 2),
      24, 0, //
      dotsPerInch & 0xFF, dotsPerInch >> 8,
      22, turned,
    ]);

/// The contents of a book. Each entry has the number of those that are a part of it.
Uint8List djvuOutline(List<({String title, String link, int parts})> entries) => djvuChunk(
  'NAVM',
  packBzz([
    ..._number(entries.length, 2),
    for (final (:title, :link, :parts) in entries) ...[
      parts,
      for (final text in [title, link]) ...[
        ..._number(utf8.encode(text).length, 3),
        ...utf8.encode(text),
      ],
    ],
  ]),
);

/// What is written on a page.
Uint8List djvuText(String text, {bool isPacked = true}) {
  final data = [..._number(utf8.encode(text).length, 3), ...utf8.encode(text), 1];
  return isPacked ? djvuChunk('TXTz', packBzz(data)) : djvuChunk('TXTa', data);
}

/// The colours of the ink as red, green and blue, and which of them each shape has.
Uint8List djvuPalette(List<int> colours, [List<int>? numbers]) => djvuChunk('FGbz', [
  if (numbers == null) 0 else 0x80,
  ..._number(colours.length, 2),
  for (final colour in colours) ...[colour & 0xFF, colour >> 8 & 0xFF, colour >> 16],
  if (numbers != null) ...[
    ..._number(numbers.length, 3),
    ...packBzz([for (final number in numbers) ..._number(number, 2)]),
  ],
]);

/// The opposite of `ZpDecoder`.
final class ZpEncoder {
  /// How far the interval is from where it began, as digits with two values each that still have to be carried over.
  final _digits = <int>[];
  int _rest = 0;
  int _low = 0;

  void encode(Uint8List states, int index, int answer) {
    final state = states[index];
    var split = _low + zpSteps[state];
    if (answer == state & 1) {
      if (split < 0x8000) {
        _low = split;
        return;
      }
      split = math.min(split, 0x6000 + (split + _low >> 2));
      if (_low >= zpLimits[state]) states[index] = zpAfterLikely[state];
      _low = split;
    } else {
      if (split >= 0x8000) split = math.min(split, 0x6000 + (split + _low >> 2));
      states[index] = zpAfterUnlikely[state];
      _low += 0x10000 - split;
      _rest -= 0x10000 - split;
    }
    _shift();
  }

  void encodeBit(int bit) {
    final split = 0x8000 + (_low >> 1);
    if (bit == 0) {
      _low = split;
    } else {
      _low += 0x10000 - split;
      _rest -= 0x10000 - split;
    }
    _shift();
  }

  void _shift() {
    while (_low >= 0x8000) {
      _low = (_low - 0x8000) * 2;
      final value = _rest * 2 + 0x10000;
      _digits.add(value >> 16);
      _rest = value & 0xFFFF;
    }
  }

  Uint8List finish() {
    final end = _rest + 0xFFFF;
    final bits = [..._digits, for (var i = 15; i >= 0; i--) end >> i & 1];
    var carry = end >> 16;
    for (var i = _digits.length - 1; i >= 0; i--) {
      final digit = _digits[i] + carry;
      bits[i] = digit & 1;
      carry = digit >> 1;
    }
    while (bits.length % 8 != 0) {
      bits.add(1);
    }
    return Uint8List.fromList([
      for (var i = 0; i < bits.length; i += 8)
        bits.sublist(i, i + 8).fold(0, (byte, bit) => byte << 1 | bit),
    ]);
  }
}

/// What was packed so far, and after that the likely answer to every question, for hundreds of millions of them.
Uint8List endless(ZpEncoder zp) => _join([zp.finish(), List.filled(20000, 0xFF)]);

/// The opposite of `unpackBzz`, for texts that are short enough to be sorted in a simple way.
Uint8List packBzz(List<int> text) {
  final zp = ZpEncoder();
  final states = Uint8List(262);
  void number(int value, int bits) {
    for (var i = bits - 1; i >= 0; i--) {
      zp.encodeBit(value >> i & 1);
    }
  }

  number(text.length + 1, 24);
  zp.encodeBit(0);
  // All ends of the text in their order, the empty one first.
  final ends = List.generate(text.length + 1, (i) => i)
    ..sort((a, b) {
      for (var i = a, j = b; ; i++, j++) {
        if (i == text.length) return -1;
        if (j == text.length) return 1;
        if (text[i] != text[j]) return text[i] - text[j];
      }
    });
  final front = List.generate(256, (i) => i);
  final often = List.filled(4, 0);
  var weight = 4;
  var previous = 3;
  for (final end in ends) {
    final place = end == 0 ? 256 : front.indexOf(text[end - 1]);
    _packPlace(zp, states, place, math.min(previous, 2));
    previous = place;
    if (place == 256) continue;
    weight += weight;
    if (weight > 0x10000000) {
      weight >>= 24;
      for (var i = 0; i < 4; i++) {
        often[i] >>= 24;
      }
    }
    final count = weight + (place < 4 ? often[place] : 0);
    var to = place;
    while (to > 3 || to > 0 && count >= often[to - 1]) {
      if (to <= 3) often[to] = often[to - 1];
      to--;
    }
    if (to < 4) often[to] = count;
    front.insert(to, front.removeAt(place));
  }
  number(0, 24);
  return zp.finish();
}

void _packPlace(ZpEncoder zp, Uint8List states, int place, int after) {
  bool ask(int state, {required bool isSo}) {
    zp.encode(states, state, isSo ? 1 : 0);
    return isSo;
  }

  if (ask(after, isSo: place == 0) || ask(3 + after, isSo: place == 1)) return;
  for (var bits = 1, state = 6; bits < 8; bits++) {
    if (ask(state, isSo: place < 2 << bits)) {
      var known = 1;
      for (var i = bits - 1; i >= 0; i--) {
        final bit = place >> i & 1;
        zp.encode(states, state + known, bit);
        known = known << 1 | bit;
      }
      return;
    }
    state += 1 << bits;
  }
}

/// A piece of ink, drawn with letters: everything but a space and a dot is black.
Shape inkOf(List<String> rows) {
  final shape = Shape(rows.fold(0, (width, row) => math.max(width, row.length)), rows.length);
  for (final (y, row) in rows.indexed) {
    for (var x = 0; x < row.length; x++) {
      if (!' .'.contains(row[x])) shape.bits[y * shape.rowBytes + (x >> 3)] |= 0x80 >> (x & 7);
    }
  }
  return shape;
}

/// A piece of ink with black where [isBlack] says so.
Shape inkWhere(int width, int height, bool Function(int x, int y) isBlack) {
  final shape = Shape(width, height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      if (isBlack(x, y)) shape.bits[y * shape.rowBytes + (x >> 3)] |= 0x80 >> (x & 7);
    }
  }
  return shape;
}

/// The opposite of `readJb2`. Everything is printed at the place of its top left dot.
final class Jb2Writer {
  Jb2Writer(this.width, this.height, {this.shared = const []}) {
    if (shared.isNotEmpty) {
      _write('record', 0, 11, 9);
      _write('dictionary', 0, _most, shared.length);
      library.addAll(shared);
    }
    _write('record', 0, 11, 0);
    _write('size', 0, _most, width);
    _write('size', 0, _most, height);
    _zp.encode(_flags, 1, 0);
  }

  static const _most = 262142;

  final int width;
  final int height;
  final List<Shape> shared;
  final library = <Shape>[];
  final _zp = ZpEncoder();
  final _flags = Uint8List(2);
  final _dots = Uint8List(1024);
  final _changedDots = Uint8List(2048);
  final _numbers = <String, (Map<String, int>, Uint8List)>{};

  /// How many numbers are written before the reader is told to forget what it knows about them.
  void forgetNumbers() {
    _write('record', 0, 11, 9);
    _numbers.clear();
  }

  void comment(String text) {
    _write('record', 0, 11, 10);
    _write('comment length', 0, _most, text.length);
    for (final letter in text.codeUnits) {
      _write('comment letter', 0, 255, letter);
    }
  }

  /// Adds a shape for later, or changes one of the [library] to get it.
  void keep(Shape shape, {int? like}) => _shape(shape, like == null ? 2 : 5, like);

  void print(
    Shape shape, {
    required int left,
    required int top,
    bool isNewLine = true,
    bool isKept = true,
    int? like,
  }) {
    _shape(shape, like == null ? (isKept ? 1 : 3) : (isKept ? 4 : 6), like);
    _place(left, top, shape.width, shape.height, isNewLine: isNewLine);
  }

  /// Prints one of the [library] as it is.
  void printAgain(int number, {required int left, required int top, bool isNewLine = true}) {
    _write('record', 0, 11, 7);
    _write('shape', 0, library.length - 1, number);
    final ink = library[number].ink;
    _place(left + ink.left, top + ink.top, ink.width, ink.height, isNewLine: isNewLine);
  }

  /// Something that is no letter.
  void printPicture(Shape shape, {required int left, required int top}) {
    _shape(shape, 8, null);
    _write('left', 1, width, left + 1);
    _write('top', 1, height, height - top);
  }

  Uint8List finish() {
    _write('record', 0, 11, 11);
    return _zp.finish();
  }

  /// Begins a shape and then has nothing but what is most likely, which costs next to nothing in the file.
  Uint8List finishInShape(int width, int height) {
    _write('record', 0, 11, 1);
    _write('width', 0, _most, width);
    _write('height', 0, _most, height);
    return endless(_zp);
  }

  void _shape(Shape shape, int record, int? like) {
    _write('record', 0, 11, record);
    if (like == null) {
      _write('width', 0, _most, shape.width);
      _write('height', 0, _most, shape.height);
      if (shape.bits.every((byte) => byte == 0)) {
        for (var i = 0; i < shape.width * shape.height; i++) {
          _zp.encode(_dots, 0, 0);
        }
      } else {
        for (var y = 0; y < shape.height; y++) {
          for (var x = 0; x < shape.width; x++) {
            _dot(_dots, shape, x, y, [
              for (final (dx, dy) in const [
                (-1, -2),
                (0, -2),
                (1, -2),
                (-2, -1),
                (-1, -1),
                (0, -1),
                (1, -1),
                (2, -1),
                (-2, 0),
                (-1, 0), //
              ])
                _isBlack(shape, x + dx, y + dy),
            ]);
          }
        }
      }
    } else {
      final model = library[like];
      final ink = model.ink;
      _write('shape', 0, library.length - 1, like);
      _write('width change', -_most - 1, _most, shape.width - ink.width);
      _write('height change', -_most - 1, _most, shape.height - ink.height);
      // The middles of both, as the specification has them: the left one of two columns, and the lower one of two rows.
      final right = (shape.width - 1) ~/ 2 - (ink.width - 1) ~/ 2 - ink.left;
      final down = shape.height ~/ 2 - ink.height ~/ 2 - ink.top;
      for (var y = 0; y < shape.height; y++) {
        for (var x = 0; x < shape.width; x++) {
          _dot(_changedDots, shape, x, y, [
            for (final (dx, dy) in const [(-1, -1), (0, -1), (1, -1), (-1, 0)])
              _isBlack(shape, x + dx, y + dy),
            for (final (dx, dy) in const [
              (0, -1),
              (-1, 0),
              (0, 0),
              (1, 0),
              (-1, 1),
              (0, 1),
              (1, 1),
            ])
              _isBlack(model, x - right + dx, y - down + dy),
          ]);
        }
      }
    }
    if (const [1, 2, 4, 5].contains(record)) library.add(shape);
  }

  void _dot(Uint8List states, Shape shape, int x, int y, List<bool> known) => _zp.encode(
    states,
    known.fold(0, (bits, isBlack) => bits << 1 | (isBlack ? 1 : 0)),
    _isBlack(shape, x, y) ? 1 : 0,
  );

  static bool _isBlack(Shape shape, int x, int y) =>
      x >= 0 && y >= 0 && x < shape.width && y < shape.height && shape.isBlack(x, y);

  // As in the format, these count from 1 and from the bottom of the page.
  int _lineLeft = 0;
  late int _lineBottom = height;
  int _lastRight = 0;
  late List<int> _bottoms = [height, height, height];

  void _place(
    int fromLeft,
    int fromTop,
    int shapeWidth,
    int shapeHeight, {
    required bool isNewLine,
  }) {
    final left = fromLeft + 1;
    final bottom = height - fromTop - shapeHeight + 1;
    _zp.encode(_flags, 0, isNewLine ? 1 : 0);
    if (isNewLine) {
      _write('new left', -_most - 1, _most, left - _lineLeft);
      _write('new top', -_most - 1, _most, bottom + shapeHeight - 1 - _lineBottom);
      _lineLeft = left;
      _lineBottom = bottom;
      _bottoms = [bottom, bottom, bottom];
    } else {
      _write('line left', -_most - 1, _most, left - _lastRight);
      _write('line bottom', -_most - 1, _most, bottom - ([..._bottoms]..sort())[1]);
      _bottoms = [_bottoms[1], _bottoms[2], bottom];
    }
    _lastRight = left + shapeWidth - 1;
  }

  /// Writes a number as the answers to whether it is at least as large as others. Each has a state that depends on all
  /// answers before it.
  void _write(String kind, int lowest, int highest, int value) {
    final (questions, states) = _numbers.putIfAbsent(kind, () => ({}, Uint8List(4096)));
    var low = lowest, high = highest, wanted = value;
    var answers = '';
    bool isAtLeast(int limit) {
      final isSo = wanted >= limit;
      if (low < limit && high >= limit) {
        _zp.encode(states, questions.putIfAbsent(answers, () => questions.length), isSo ? 1 : 0);
      }
      answers += isSo ? '1' : '0';
      return isSo;
    }

    if (!isAtLeast(0)) (low, high, wanted) = (-high - 1, -low - 1, -wanted - 1);
    var first = 0, size = 1;
    while (isAtLeast(first + size)) {
      first += size;
      size *= 2;
    }
    while (size > 1) {
      size ~/= 2;
      if (isAtLeast(first + size)) first += size;
    }
  }
}

// What follows cannot be made here, because packing pictures is much more work than unpacking them.

/// The colours of the pictures below, as red, green and blue: two ramps with a round patch on them.
List<int> colourAt(int x, int y, int width, int height) {
  final fromMiddle = math.pow(x / width - 0.5, 2) + math.pow(y / height - 0.5, 2);
  return [80 + 100 * x ~/ (width - 1), 80 + 100 * y ~/ (height - 1), fromMiddle < 0.09 ? 90 : 160];
}

/// The picture of [colourAt] with 160 by 130 points, which `c44` of DjVuLibre has packed in three steps.
const colourWaves = [
  'AEoBAgCgAIKA//hs788DHWqj+CuVsvnVMVP/Swettb0m98z0CddJx6ohQ7d//////jrbnyshOE9U2vNXFGrVuB3cgciqf//+UF7MPpgVZQtaU/'
      'Ut99r6HFN8+/lMTwfrSW/flxBDm+EL/79ZbD48kh+OH6spNiu+QzfNXgL78Rr/DSG1gY68MyIzmOy2Mq8zC0UwzU+N/QqX',
  'AQ//4QWG/UtnIZ+MjamOaPBGeFOOlLFpZ2WF2DZU0xXmOj3LO32B04mNzc+kIqoC7of7dae5/GuqV0qozD3dd9MAbjigtdGOQSFpcVfcOm6SDN'
      '141T0G6Kvwbz1fv8judZraAkJEk77V6rEsNiPoj9XwsJ//wibusqu0VQ55Deh1DPtzAwWWvbNQSPLGdM8aapyNCGzcPorxB8UsBO+KL4UIzghh'
      'wLrgluDujeDpiYOxlc4vhqXUEz9IPprjI6yTxIvW3Ktuq3YP',
  'Agr3uZwjrymn/MyhMHNZBAnmUnpoxARwnrWH8RsXVzyiVYzoh71fnETId5QpK0L2m5zM7Qs6O5Rjnwe2rmcUGwCrl4GagJy4d2dvJJLn/ky8lV'
      'I1hNHV1vVRtRNb11XK2Bnu3rWIAZ1bdIL+NMqHHe5kqb7xd/fiydvY7d6csvlUNi+mzfvlXcaDhFAiA69CwLdD7ovI9gtt86VDupKxggeFjCDH'
      '5GFUuJWU7hFg6grNBMcIlCmuuop8FrdZ5qVY2jvyFbIudfQTU8RzzfIIWbQuJWhIMEcKvDf3lDjBrTmcxw/KPEmsvRiKNzpC61PMNhVa0TKnJX'
      '8=',
];

/// The same without colours.
const greyWaves = 'AFqBAgCgAIIA86mzbuGHYH4pof0CA/SkwxDlydPXysOF8Wcr1udfyju9gtSr7A6RulE=';
