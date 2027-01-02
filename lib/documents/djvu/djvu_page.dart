import 'dart:math' as math;
import 'dart:typed_data';

import 'package:rooklab/documents/djvu/bzz.dart';
import 'package:rooklab/documents/djvu/jb2.dart';
import 'package:rooklab/documents/djvu/wavelet_picture.dart';
import 'package:rooklab/documents/document.dart';

const _damaged = DocumentException(DocumentProblem.damaged, 'A page cannot be read');

/// What a page says about itself.
final class DjvuInfo {
  factory DjvuInfo(Uint8List chunk) {
    if (chunk.length < 4) throw _damaged;
    final width = chunk[0] << 8 | chunk[1];
    final height = chunk[2] << 8 | chunk[3];
    if (width == 0 || height == 0 || width * height > _maxPoints) throw _damaged;
    // What follows is missing in old files.
    final dots = chunk.length >= 8 ? chunk[6] | chunk[7] << 8 : 0;
    return DjvuInfo._(
      width,
      height,
      dotsPerInch: dots >= 25 && dots <= 6000 ? dots : 300,
      quarterTurns: switch (chunk.length >= 10 ? chunk[9] & 7 : 1) {
        6 => 1,
        2 => 2,
        5 => 3,
        _ => 0,
      },
    );
  }

  const DjvuInfo._(
    this.width,
    this.height, {
    required this.dotsPerInch,
    required this.quarterTurns,
  });

  /// A large page of a magazine with 1200 dots for each inch.
  static const _maxPoints = 200 * 1000 * 1000;

  /// The size in dots, before it is turned.
  final int width;
  final int height;
  final int dotsPerInch;

  /// How often it is turned to the left.
  final int quarterTurns;
}

/// A page that is ready to be drawn. It has up to three layers: the paper with its pictures, the ink, and what says
/// where there is ink.
final class DjvuPage {
  DjvuPage(
    this.info, {
    WaveletPicture? background,
    WaveletPicture? foreground,
    Jb2Image? mask,
    DjvuPalette? palette,
  }) : _background = background == null ? null : _Layer(background, info),
       _foreground = foreground == null ? null : _Layer(foreground, info),
       _mask = mask == null ? null : _flatten(mask, info),
       _inks = mask != null && palette != null ? _Inks(mask, palette) : null;

  /// The ink says itself how large it is. Nothing is reserved for it before that is known to be right.
  static Shape _flatten(Jb2Image mask, DjvuInfo info) =>
      mask.width == info.width && mask.height == info.height ? mask.flatten() : throw _damaged;

  final DjvuInfo info;
  final _Layer? _background;
  final _Layer? _foreground;
  final Shape? _mask;
  final _Inks? _inks;

  /// Draws it as [PageSource] wants it.
  Uint8List draw({required int width, required int height, required PagePart part}) {
    final (:left, :top, width: w, height: h) = part;
    // Where the part is before the page is turned.
    final right = width - left - w;
    final bottom = height - top - h;
    return switch (info.quarterTurns) {
      1 => _turn(_draw(height, width, (left: bottom, top: left, width: h, height: w)), h, w, 1),
      2 => _turn(_draw(width, height, (left: right, top: bottom, width: w, height: h)), w, h, 2),
      3 => _turn(_draw(height, width, (left: top, top: right, width: h, height: w)), h, w, 3),
      _ => _draw(width, height, part),
    };
  }

  static Uint8List _turn(Uint8List pixels, int width, int height, int quarterTurns) {
    final from = Uint32List.sublistView(pixels);
    final to = Uint32List(from.length);
    for (var y = 0, at = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final place = switch (quarterTurns) {
          1 => (width - 1 - x) * height + y,
          2 => to.length - 1 - at,
          _ => x * height + height - 1 - y,
        };
        to[place] = from[at++];
      }
    }
    return Uint8List.sublistView(to);
  }

  Uint8List _draw(int width, int height, PagePart part) {
    final pixels = Uint8List(part.width * part.height * 4)
      ..fillRange(0, part.width * part.height * 4, 255);
    final paper = _background?.sampler(width, height, part);
    final ink = _foreground?.sampler(width, height, part);
    final cover = switch (_mask) {
      final mask? => _Coverage(mask, width, height, part),
      null => null,
    };
    final inks = _inks;
    final colours = inks == null ? null : Float64List(part.width * 4);
    final rowLength = part.width * 4;
    for (var y = 0; y < part.height; y++) {
      final row = Uint8List.sublistView(pixels, y * rowLength, (y + 1) * rowLength);
      paper?.readRow(y, row);
      final covered = cover?.readRow(y);
      if (covered == null) continue;
      final inkRow = ink?.readRow(y, null);
      if (inks != null) {
        colours!.fillRange(0, colours.length, 0);
        cover!.addInks(y, inks, colours);
      }
      for (var x = 0, at = 0; x < part.width; x++, at += 4) {
        final share = covered[x];
        if (share < 0.002) continue;
        var red = 0.0, green = 0.0, blue = 0.0;
        if (colours != null && colours[at + 3] > 0) {
          final amount = colours[at + 3];
          red = colours[at] / amount;
          green = colours[at + 1] / amount;
          blue = colours[at + 2] / amount;
        } else if (inkRow != null) {
          red = inkRow[at].toDouble();
          green = inkRow[at + 1].toDouble();
          blue = inkRow[at + 2].toDouble();
        }
        final rest = 1 - share;
        row[at] = (row[at] * rest + red * share + 0.5).toInt();
        row[at + 1] = (row[at + 1] * rest + green * share + 0.5).toInt();
        row[at + 2] = (row[at + 2] * rest + blue * share + 0.5).toInt();
      }
    }
    return pixels;
  }
}

/// How much of each pixel is covered with ink.
final class _Coverage {
  _Coverage(this._mask, int width, int height, this._part)
    : _pixelsPerDot = width / _mask.width,
      _dotsPerPixel = _mask.height / height;

  final Shape _mask;
  final PagePart _part;
  final double _pixelsPerDot;
  final double _dotsPerPixel;

  late final _row = Float64List(_part.width);
  late final _dots = Float64List(_part.width);
  int _lastDots = -1;

  /// Calls [use] for each row of dots that is at the pixels of row [y], with how much of them it covers.
  void _forDots(int y, void Function(int row, double share) use) {
    final top = (_part.top + y) * _dotsPerPixel;
    final bottom = math.min(top + _dotsPerPixel, _mask.height.toDouble());
    for (var row = top.toInt(); row < bottom; row++) {
      final share = (math.min(row + 1, bottom) - math.max(row, top)) / _dotsPerPixel;
      if (share > 0) use(row, share);
    }
  }

  Float64List readRow(int y) {
    _row.fillRange(0, _row.length, 0);
    _forDots(y, (row, share) {
      if (_lastDots != row) {
        _lastDots = row;
        _dots.fillRange(0, _dots.length, 0);
        _addRow(_mask, row, 0, _dots, 1);
      }
      for (var x = 0; x < _row.length; x++) {
        _row[x] += _dots[x] * share;
      }
    });
    return _row;
  }

  /// Adds up red, green and blue of the ink at each pixel, and after them how much there is of it.
  void addInks(int y, _Inks inks, Float64List colours) => _forDots(y, (row, share) {
    inks.forEachAt(row, (shape, left, shapeRow, colour) {
      _addRow(shape, shapeRow, left, colours, share, colour: colour);
    });
  });

  /// Adds to [sums] how much of each pixel is covered by a row of [shape], which begins [left] dots from the edge of the
  /// page. If there is a [colour], each pixel has four numbers there: the three parts of it come first.
  void _addRow(Shape shape, int row, int left, Float64List sums, double share, {int? colour}) {
    final red = (colour ?? 0) >> 16, green = (colour ?? 0) >> 8 & 0xFF, blue = (colour ?? 0) & 0xFF;
    final end = (_part.left + _part.width) / _pixelsPerDot - left;
    var dot = math.max(0, (_part.left / _pixelsPerDot).floor() - left);
    while (true) {
      dot = shape.nextBlack(row, dot);
      if (dot >= shape.width || dot >= end) return;
      final next = shape.nextWhite(row, dot);
      final from = math.max<double>(0, (left + dot) * _pixelsPerDot - _part.left);
      final to = math.min<double>(
        _part.width.toDouble(),
        (left + next) * _pixelsPerDot - _part.left,
      );
      for (var x = from.toInt(); x < to; x++) {
        final covered = (math.min(x + 1.0, to) - math.max(x.toDouble(), from)) * share;
        if (colour == null) {
          sums[x] += covered;
        } else {
          sums[x * 4] += red * covered;
          sums[x * 4 + 1] += green * covered;
          sums[x * 4 + 2] += blue * covered;
          sums[x * 4 + 3] += covered;
        }
      }
      dot = next;
    }
  }
}

/// A picture that is stretched over the page. Each of its points is several dots wide and high.
final class _Layer {
  _Layer(this._picture, DjvuInfo info)
    : _dotsX = _dotsPerPoint(info.width, _picture.width, info.height, _picture.height),
      _dotsY = _dotsPerPoint(info.height, _picture.height, info.width, _picture.width),
      _width = info.width,
      _height = info.height;

  final WaveletPicture _picture;
  final int _width;
  final int _height;
  final double _dotsX;
  final double _dotsY;

  /// Up to 12, and a whole number, because the last point can go beyond the page.
  static double _dotsPerPoint(int dots, int points, int otherDots, int otherPoints) {
    for (var size = 1; size <= 12; size++) {
      if ((dots + size - 1) ~/ size == points && (otherDots + size - 1) ~/ size == otherPoints) {
        return size.toDouble();
      }
    }
    return dots / points;
  }

  /// What was drawn last, because the parts of a page mostly follow one another.
  ({int halvings, int width, int height, Uint8List rgb})? _drawn;

  _Sampler sampler(int width, int height, PagePart part) {
    final pointsPerPixel = math.min(_width / width / _dotsX, _height / height / _dotsY);
    var halvings = _picture.leastHalvings;
    while (halvings < 3 && pointsPerPixel >= 2 << halvings) {
      halvings++;
    }
    var drawn = _drawn;
    if (drawn == null || drawn.halvings != halvings) {
      _drawn = null;
      final (width: w, height: h, :rgb) = _picture.draw(halvings: halvings);
      drawn = _drawn = (halvings: halvings, width: w, height: h, rgb: rgb);
    }
    final apart = 1 << halvings;
    return _Sampler(
      drawn.rgb,
      drawn.width,
      columns: _places(part.left, part.width, _width / width / _dotsX, apart, drawn.width),
      // Everything is counted from the bottom of the page.
      rows: [
        for (final (:first, :second, :share) in _places(
          height - part.top - part.height,
          part.height,
          _height / height / _dotsY,
          apart,
          drawn.height,
        ).reversed)
          (first: drawn.height - 1 - first, second: drawn.height - 1 - second, share: share),
      ],
    );
  }

  /// The two points that are nearest to each pixel, and how much of the second one it gets, in parts of 256.
  static List<_Place> _places(
    int start,
    int length,
    double pointsPerPixel,
    int apart,
    int points,
  ) => [
    for (var i = start; i < start + length; i++)
      () {
        final at = math
            .max(0, math.min(points - 1, ((i + 0.5) * pointsPerPixel - 0.5) / apart))
            .toDouble();
        final first = at.toInt();
        return (
          first: first,
          second: math.min(first + 1, points - 1),
          share: ((at - first) * 256).round(),
        );
      }(),
  ];
}

typedef _Place = ({int first, int second, int share});

final class _Sampler {
  _Sampler(this._rgb, this._width, {required this.columns, required this.rows});

  final Uint8List _rgb;
  final int _width;
  final List<_Place> columns;
  final List<_Place> rows;

  late final _own = Uint8List(columns.length * 4);

  /// Puts red, green and blue of a row of pixels into [to], or into a list of its own.
  Uint8List readRow(int y, Uint8List? to) {
    final into = to ?? _own;
    final (first: upper, second: lower, share: down) = rows[y];
    var at = 0;
    for (final (:first, :second, :share) in columns) {
      final a = (upper * _width + first) * 3;
      final b = (upper * _width + second) * 3;
      final c = (lower * _width + first) * 3;
      final d = (lower * _width + second) * 3;
      for (var i = 0; i < 3; i++) {
        final above = _rgb[a + i] * (256 - share) + _rgb[b + i] * share;
        final below = _rgb[c + i] * (256 - share) + _rgb[d + i] * share;
        into[at + i] = (above * (256 - down) + below * down + 0x8000) >> 16;
      }
      at += 4;
    }
    return into;
  }
}

/// The colours of the ink, and which shape has which.
final class DjvuPalette {
  factory DjvuPalette(Uint8List chunk) {
    if (chunk.length < 3) throw _damaged;
    final count = chunk[1] << 8 | chunk[2];
    final end = 3 + count * 3;
    if (count == 0 || chunk.length < end) throw _damaged;
    final colours = [
      for (var at = 3; at < end; at += 3) chunk[at + 2] << 16 | chunk[at + 1] << 8 | chunk[at],
    ];
    if (chunk[0] & 0x80 == 0) return DjvuPalette._(colours, Uint8List(0));
    if (chunk.length < end + 3) throw _damaged;
    return DjvuPalette._(colours, unpackBzz(Uint8List.sublistView(chunk, end + 3)));
  }

  DjvuPalette._(this._colours, this._numbers);

  final List<int> _colours;

  /// Two bytes for each shape that is printed.
  final Uint8List _numbers;

  /// The colour of a shape as red, green and blue.
  int colourOf(int print) {
    final at = print * 2;
    final number = at + 1 < _numbers.length ? _numbers[at] << 8 | _numbers[at + 1] : 0;
    return number < _colours.length ? _colours[number] : 0;
  }
}

/// The shapes of a page with their colours, in an order in which those at a certain height are found fast.
final class _Inks {
  _Inks(Jb2Image mask, DjvuPalette palette) {
    _bands = List.generate((mask.height >> _bandBits) + 1, (_) => []);
    for (final (i, (:shape, :left, :top)) in mask.prints.indexed) {
      final ink = (shape: shape, left: left, top: top, colour: palette.colourOf(i));
      final last = math.min(mask.height, top + shape.height) - 1;
      for (var band = math.max(0, top) >> _bandBits; band <= last >> _bandBits; band++) {
        _bands[band].add(ink);
      }
    }
  }

  static const _bandBits = 6;
  late final List<List<({Shape shape, int left, int top, int colour})>> _bands;

  void forEachAt(int row, void Function(Shape shape, int left, int shapeRow, int colour) use) {
    for (final (:shape, :left, :top, :colour) in _bands[row >> _bandBits]) {
      if (row >= top && row < top + shape.height) use(shape, left, row - top, colour);
    }
  }
}
