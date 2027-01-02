import 'dart:math' as math;
import 'dart:typed_data';

import 'package:rooklab/documents/djvu/zp_decoder.dart';
import 'package:rooklab/documents/document.dart';

/// A letter or another piece of ink, as black and white points.
final class Shape {
  Shape(this.width, this.height)
    : rowBytes = (width + 7) >> 3,
      bits = Uint8List(((width + 7) >> 3) * height);

  final int width;
  final int height;
  final int rowBytes;

  /// A bit for each point, row by row from the top left. 1 is black.
  final Uint8List bits;

  /// The smallest area with all black points in it. Without any, it is empty, and its left and its top are where the
  /// format has them then.
  late final ({int left, int top, int width, int height}) ink = _findInk();

  ({int left, int top, int width, int height}) _findInk() {
    var left = width, right = -1, top = height, bottom = -1;
    for (var y = 0; y < height; y++) {
      final first = nextBlack(y, 0);
      if (first == width) continue;
      top = math.min(top, y);
      bottom = y;
      left = math.min(left, first);
      var last = width - 1;
      while (last > right && !isBlack(last, y)) {
        last--;
      }
      right = math.max(right, last);
    }
    if (bottom < 0) return (left: 0, top: height, width: 0, height: 0);
    return (left: left, top: top, width: right - left + 1, height: bottom - top + 1);
  }

  bool isBlack(int x, int y) => bits[y * rowBytes + (x >> 3)] & 0x80 >> (x & 7) != 0;

  /// The first black point in a row from [x] on, or the width if there is none.
  int nextBlack(int y, int x) => _next(y, x, 0);

  /// The first white point in a row from [x] on, or the width if there is none.
  int nextWhite(int y, int x) => _next(y, x, 0xFF);

  int _next(int y, int x, int other) {
    final row = y * rowBytes;
    var at = x;
    while (at < width) {
      final found = (bits[row + (at >> 3)] ^ other) & 0xFF >> (at & 7);
      if (found != 0) return math.min(width, (at & ~7) + 8 - found.bitLength);
      at = (at | 7) + 1;
    }
    return width;
  }

  /// Puts a row into [points], one byte for each, from the place [from] on. What is outside of the shape is white.
  void copyRow(int y, Uint8List points, int from) {
    points.fillRange(0, points.length, 0);
    if (y < 0 || y >= height) return;
    final row = y * rowBytes;
    for (var x = math.max(0, -from), end = math.min(width, points.length - from); x < end; x++) {
      points[from + x] = bits[row + (x >> 3)] >> (7 - (x & 7)) & 1;
    }
  }
}

/// A page in black and white: a number of shapes, and where each of them is printed.
final class Jb2Image {
  Jb2Image._(this.width, this.height);

  final int width;
  final int height;

  /// The shapes in the order in which they are printed, each with the place of its top left point. They can go beyond
  /// the page.
  final prints = <({Shape shape, int left, int top})>[];

  /// Each byte that is looked at, and each row. Some files print the same large shape a million times.
  static const _maxCost = 200 * 1000 * 1000;

  /// The whole page as one shape.
  Shape flatten() {
    final page = Shape(width, height);
    final to = page.bits;
    var cost = 0;
    for (final (:shape, :left, :top) in prints) {
      final from = shape.bits;
      final shift = left & 7;
      final firstByte = left >> 3;
      final end = math.min(shape.height, height - top);
      cost += math.max(0, end) * (shape.rowBytes + 4);
      if (cost > _maxCost) throw _damaged;
      for (var y = math.max(0, -top); y < end; y++) {
        final row = y * shape.rowBytes;
        final pageRow = (y + top) * page.rowBytes;
        for (var i = 0; i < shape.rowBytes; i++) {
          final byte = from[row + i];
          if (byte == 0) continue;
          final at = firstByte + i;
          if (at >= 0 && at < page.rowBytes) to[pageRow + at] |= byte >> shift;
          if (shift > 0 && at >= -1 && at + 1 < page.rowBytes) {
            to[pageRow + at + 1] |= byte << (8 - shift);
          }
        }
      }
    }
    return page;
  }
}

/// Reads the black and white points of a page: appendix 2 of the specification. The [dictionary] has shapes that
/// several pages share.
Jb2Image readJb2(Uint8List data, {List<Shape> dictionary = const []}) =>
    _Jb2Reader(data, dictionary).read().image;

/// Reads shapes that several pages share. They can begin with those of another [dictionary].
List<Shape> readJb2Dictionary(Uint8List data, {List<Shape> dictionary = const []}) =>
    _Jb2Reader(data, dictionary).read().library;

const _damaged = DocumentException(DocumentProblem.damaged, 'The ink of a page cannot be read');

/// The kinds of numbers. Each kind has states of its own, because its numbers are alike.
enum _Number {
  commentLength,
  commentLetter,
  record,
  shape,
  width,
  height,
  widthChange,
  heightChange,
  left,
  top,
  newLineLeft,
  newLineTop,
  lineLeft,
  lineBottom,
  imageSize,
  dictionarySize,
}

final class _Jb2Reader {
  _Jb2Reader(Uint8List data, this._dictionary) : _zp = ZpDecoder(data);

  final ZpDecoder _zp;
  final List<Shape> _dictionary;

  static const _most = 262142;

  /// What a page may cost: about a nanosecond or two each. A page of 1200 dots for each inch has 140 million points. Some
  /// files are made to keep a reader busy for ever, because the format needs next to nothing for what is always the same.
  static const _maxCost = 300 * 1000 * 1000;
  static const _maxShapes = 100 * 1000;
  static const _maxPrints = 300 * 1000;
  int _cost = 0;

  void _spend(int cost) {
    _cost += cost;
    if (_cost > _maxCost) throw _damaged;
  }

  final _shapePoints = Uint8List(1 << 10);
  final _changedPoints = Uint8List(1 << 11);

  /// The states of whether a new line begins, and of a flag that nobody has ever used.
  final _flags = Uint8List(2);

  /// The questions after which a number is known. Each has a state, and two that follow it in [_next], after no and after
  /// yes. The first ones are for each kind of numbers. 0 is none yet.
  Uint8List _states = Uint8List(1024);
  Int32List _next = Int32List(2048);
  int _questions = _Number.values.length + 1;

  void _forgetNumbers() {
    _states.fillRange(0, _questions, 0);
    _next.fillRange(0, _questions * 2, 0);
    _questions = _Number.values.length + 1;
  }

  int _read(_Number kind, int lowest, int highest) {
    var low = lowest, high = highest;
    var question = kind.index + 1;
    var answer = -1;
    bool isAtLeast(int limit) {
      if (answer >= 0) {
        final next = question * 2 + answer;
        question = _next[next];
        if (question == 0) {
          // On its own line, because it can put another list in the place of _next.
          question = _addQuestion();
          _next[next] = question;
        }
      }
      final isSo = low >= limit || (high >= limit && _zp.decode(_states, question) == 1);
      answer = isSo ? 1 : 0;
      return isSo;
    }

    final isNegative = !isAtLeast(0);
    if (isNegative) (low, high) = (-high - 1, -low - 1);
    // First the range that it is in, each twice as large as the one before, and then the place in it.
    var first = 0, size = 1;
    while (isAtLeast(first + size)) {
      first += size;
      size *= 2;
    }
    while (size > 1) {
      size ~/= 2;
      if (isAtLeast(first + size)) first += size;
    }
    return isNegative ? -first - 1 : first;
  }

  int _addQuestion() {
    if (_questions == _states.length) {
      _states = Uint8List(_questions * 2)..setRange(0, _questions, _states);
      _next = Int32List(_questions * 4)..setRange(0, _questions * 2, _next);
    }
    return _questions++;
  }

  ({Jb2Image image, List<Shape> library}) read() {
    final library = <Shape>[];
    Jb2Image? image;
    while (true) {
      // So much is a record without any points.
      _spend(64);
      final record = _read(_Number.record, 0, 11);
      switch (record) {
        case 0 when image == null:
          final width = _read(_Number.imageSize, 0, _most);
          final height = _read(_Number.imageSize, 0, _most);
          _zp.decode(_flags, 1);
          image = Jb2Image._(width, height);
          _startLine(left: 0, bottom: height);
        case 9 when image == null:
          final count = _read(_Number.dictionarySize, 0, _most);
          if (count != _dictionary.length || library.isNotEmpty) throw _damaged;
          library.addAll(_dictionary);
        case 9:
          _forgetNumbers();
        case 10:
          for (var left = _read(_Number.commentLength, 0, _most); left > 0; left--) {
            _spend(16);
            _read(_Number.commentLetter, 0, 255);
          }
        case 11 when image != null:
          return (image: image, library: library);
        case >= 1 && <= 8 when image != null:
          _readShape(record, image, library);
        default:
          throw _damaged;
      }
    }
  }

  void _readShape(int record, Jb2Image image, List<Shape> library) {
    final Shape shape;
    Shape? model;
    if (record >= 4 && record <= 7) {
      if (library.isEmpty) throw _damaged;
      model = library[_read(_Number.shape, 0, library.length - 1)];
    }
    switch (record) {
      case <= 3 || 8:
        final width = _read(_Number.width, 0, _most);
        shape = _readPoints(_newShape(width, _read(_Number.height, 0, _most)));
      case <= 6:
        final width = model!.ink.width + _read(_Number.widthChange, -_most - 1, _most);
        final height = model.ink.height + _read(_Number.heightChange, -_most - 1, _most);
        shape = _readChangedPoints(_newShape(width, height), model);
      default:
        shape = model!;
    }
    switch (record) {
      case 1 || 3 || 4 || 6:
        _readPlace(image, shape, left: 0, top: 0, width: shape.width, height: shape.height);
      case 7:
        // What is white around it does not count here.
        final (:left, :top, :width, :height) = shape.ink;
        _readPlace(image, shape, left: left, top: top, width: width, height: height);
      case 8:
        final left = _read(_Number.left, 1, math.max(1, image.width)) - 1;
        final top = image.height - _read(_Number.top, 1, math.max(1, image.height));
        image.prints.add((shape: shape, left: left, top: top));
    }
    if (record case 1 || 2 || 4 || 5) library.add(shape);
    if (library.length - _dictionary.length > _maxShapes || image.prints.length > _maxPrints) {
      throw _damaged;
    }
  }

  Shape _newShape(int width, int height) {
    if (width < 0 || height < 0) throw _damaged;
    // Even one without any points takes some time.
    _spend((width + 32) * (height + 1));
    return Shape(width, height);
  }

  /// Each point is a guess from ten that are known already: five in the row above, three above that, and two before it.
  Shape _readPoints(Shape shape) {
    final width = shape.width;
    // There are white points around it. The first one of a row is at 2.
    var above2 = Uint8List(width + 5), above = Uint8List(width + 5), row = Uint8List(width + 5);
    final bits = shape.bits;
    for (var y = 0, start = 0; y < shape.height; y++, start += shape.rowBytes) {
      var known = above2[2] << 8 | above2[3] << 7 | above[2] << 4 | above[3] << 3 | above[4] << 2;
      for (var x = 0; x < width; x++) {
        final point = _zp.decode(_shapePoints, known);
        row[x + 2] = point;
        if (point != 0) bits[start + (x >> 3)] |= 0x80 >> (x & 7);
        known =
            known << 1 & 0x37A |
            above2[math.min(x + 4, width + 4)] << 7 |
            above[x + 5 > width + 4 ? width + 4 : x + 5] << 2 |
            point;
      }
      (above2, above, row) = (above, row, above2);
    }
    return shape;
  }

  /// The same for a shape that is much like a [model]: from four points that are known already, and seven of the model.
  Shape _readChangedPoints(Shape shape, Shape model) {
    final Shape(:width, :height, :bits) = shape;
    final ink = model.ink;
    // The middles of both are at the same place.
    final right = width - width ~/ 2 - (ink.width - ink.width ~/ 2) - ink.left;
    final down = height ~/ 2 - ink.height ~/ 2 - ink.top;
    var above = Uint8List(width + 5), row = Uint8List(width + 5);
    var modelAbove = Uint8List(width + 5);
    var modelRow = Uint8List(width + 5);
    var modelBelow = Uint8List(width + 5);
    model
      ..copyRow(-1 - down, modelAbove, 2 + right)
      ..copyRow(-down, modelRow, 2 + right);
    for (var y = 0, start = 0; y < height; y++, start += shape.rowBytes) {
      model.copyRow(y + 1 - down, modelBelow, 2 + right);
      var known =
          above[2] << 9 |
          above[3] << 8 |
          modelAbove[2] << 6 |
          modelRow[1] << 5 |
          modelRow[2] << 4 |
          modelRow[3] << 3 |
          modelBelow[1] << 2 |
          modelBelow[2] << 1 |
          modelBelow[3];
      for (var x = 0; x < width; x++) {
        final point = _zp.decode(_changedPoints, known);
        row[x + 2] = point;
        if (point != 0) bits[start + (x >> 3)] |= 0x80 >> (x & 7);
        known =
            known << 1 & 0x636 |
            above[x + 4] << 8 |
            point << 7 |
            modelAbove[x + 3] << 6 |
            modelRow[x + 4] << 3 |
            modelBelow[x + 4];
      }
      (above, row) = (row, above);
      (modelAbove, modelRow, modelBelow) = (modelRow, modelBelow, modelAbove);
    }
    return shape;
  }

  /// The line that is being printed: where its first shape begins, where the last one ends, and the lower edges of the
  /// last three. All of these count from 1, and from the bottom of the page, as in the format.
  int _lineLeft = 0;
  int _lineBottom = 0;
  int _lastRight = 0;
  List<int> _bottoms = const [0, 0, 0];

  void _startLine({required int left, required int bottom}) {
    _lineLeft = left;
    _lineBottom = bottom;
    _bottoms = [bottom, bottom, bottom];
  }

  /// Prints a [shape] beside the last one, or at the start of a new line. Only its part at [left] and [top] with this
  /// [width] and [height] is looked at for that.
  void _readPlace(
    Jb2Image image,
    Shape shape, {
    required int left,
    required int top,
    required int width,
    required int height,
  }) {
    final int x, bottom;
    if (_zp.decode(_flags, 0) == 1) {
      x = _lineLeft + _read(_Number.newLineLeft, -_most - 1, _most);
      bottom = _lineBottom + _read(_Number.newLineTop, -_most - 1, _most) - height + 1;
      _startLine(left: x, bottom: bottom);
    } else {
      x = _lastRight + _read(_Number.lineLeft, -_most - 1, _most);
      final sorted = [..._bottoms]..sort();
      bottom = sorted[1] + _read(_Number.lineBottom, -_most - 1, _most);
      _bottoms = [_bottoms[1], _bottoms[2], bottom];
    }
    _lastRight = x + width - 1;
    image.prints.add((
      shape: shape,
      left: x - 1 - left,
      top: image.height - (bottom - 1) - height - top,
    ));
  }
}
