import 'dart:math' as math;
import 'dart:typed_data';

import 'package:rooklab/documents/djvu/zp_decoder.dart';
import 'package:rooklab/documents/document.dart';

const _damaged = DocumentException(DocumentProblem.damaged, 'A picture cannot be read');

/// A picture in colour that is stored as waves of several lengths ("IW44"), with one chunk after the other making it
/// clearer: appendix 1 of the specification.
///
/// Each square of 32 by 32 points has 1024 waves for each of its one or three channels, from the longest to the
/// shortest, in "buckets" of 16. Most of the buckets have nothing in them, and take no memory then.
final class WaveletPicture {
  /// Begins with its first [chunk]. More can follow with [add].
  factory WaveletPicture(Uint8List chunk) {
    if (chunk.length < 9 || chunk[0] != 0 || chunk[2] & 0x7F != 1) throw _damaged;
    final width = chunk[4] << 8 | chunk[5];
    final height = chunk[6] << 8 | chunk[7];
    if (width == 0 || height == 0 || width * height > _maxPoints) throw _damaged;
    final blocks = ((width + 31) >> 5) * ((height + 31) >> 5);
    return WaveletPicture._(width, height, [
      for (var i = 0; i < (chunk[2] & 0x80 == 0 ? 3 : 1); i++) _Channel(blocks),
    ], chunk[8] & 0x7F).._addSlices(chunk, 9);
  }

  WaveletPicture._(this.width, this.height, this._channels, this._colourDelay);

  final int width;
  final int height;

  /// The brightness, and for a picture with colours the two of them.
  final List<_Channel> _channels;

  /// How many slices there are before the first one with colours.
  int _colourDelay;
  int _chunks = 1;
  int _cost = 0;

  /// A page of this size that is printed at 600 dots for each inch is larger than any book.
  static const _maxPoints = 60 * 1000 * 1000;

  /// How many waves may be looked at. Some files are made to keep a reader busy for ever.
  static const _maxCost = 400 * 1000 * 1000;

  void add(Uint8List chunk) {
    if (chunk.length < 2 || chunk[0] != _chunks & 0xFF) throw _damaged;
    _chunks++;
    _addSlices(chunk, 2);
  }

  void _addSlices(Uint8List chunk, int start) {
    final zp = ZpDecoder(Uint8List.sublistView(chunk, start));
    for (var slice = 0; slice < chunk[1]; slice++) {
      for (final (i, channel) in _channels.indexed) {
        if (i == 0 || _colourDelay == 0) _cost += channel.readSlice(zp);
      }
      if (_colourDelay > 0) _colourDelay--;
      if (_cost > _maxCost) throw _damaged;
    }
  }

  /// How often a picture is halved at least, because a phone has no memory for more points than this.
  int get leastHalvings {
    var halvings = 0;
    while ((width >> halvings) * (height >> halvings) > 16 * 1000 * 1000) {
      halvings++;
    }
    return halvings;
  }

  /// The picture as red, green and blue, from the top left. With [halvings] only every second, fourth or eighth point of
  /// each row and column is made, counted from the bottom left, which takes far less time and memory.
  ({int width, int height, Uint8List rgb}) draw({int halvings = 0}) {
    assert(halvings >= leastHalvings && halvings <= 3, 'The longest waves are 32 points long');
    final round = (1 << halvings) - 1;
    final w = (width + round) >> halvings;
    final h = (height + round) >> halvings;
    final rgb = Uint8List(w * h * 3);
    final blocksInRow = (width + 31) >> 5;
    for (final (channel, waves) in _channels.indexed) {
      final points = waves.draw(w, h, blocksInRow, halvings);
      for (var y = 0, at = 0; y < h; y++) {
        var from = (h - 1 - y) * w;
        for (var x = 0; x < w; x++, at += 3) {
          final value = math.max(-128, math.min(127, (points[from++] + 32) >> 6));
          // First all brightness, then what the colours change about it.
          switch (channel) {
            case 0:
              rgb[at] = rgb[at + 1] = rgb[at + 2] = _channels.length == 1
                  ? 127 - value
                  : value + 128;
            case 1:
              // The green one has to wait for the other colour, because it can go below 0 in between.
              rgb[at + 1] = value + 128;
              rgb[at + 2] = _byte(rgb[at] - (value >> 2) + value * 2);
            default:
              final light = rgb[at];
              final red = value + (value >> 1);
              rgb[at] = _byte(light + red);
              rgb[at + 1] = _byte(light - ((rgb[at + 1] - 128) >> 2) - (red >> 1));
          }
        }
      }
    }
    return (width: w, height: h, rgb: rgb);
  }

  static int _byte(int value) => math.max(0, math.min(255, value));
}

/// The waves of one channel.
final class _Channel {
  _Channel(this._blocks) : _places = Int32List(_blocks * 64);

  final int _blocks;

  /// Where each bucket is in [_waves]. 0 if there is nothing in it.
  final Int32List _places;
  Int16List _waves = Int16List(1 << 12);
  int _used = 16;

  /// Which of the ten lengths of waves is next.
  int _band = 0;

  /// The first bucket of each length, and the number of all.
  static const _firstBucket = [0, 1, 2, 3, 4, 8, 12, 16, 32, 48, 64];

  /// How exact the waves of each length are by now, as the size of the next step. The longest ones differ.
  final _steps = Int32List.fromList([
    0, 0x20000, 0x20000, 0x40000, 0x40000, 0x40000, 0x80000, 0x40000, 0x40000, 0x80000, //
  ]);
  final _longSteps = Int32List.fromList([
    0x4000, 0x8000, 0x8000, 0x10000, 0x10000, 0x10000, 0x10000, 0x10000, //
    0x10000, 0x10000, 0x10000, 0x10000, 0x20000, 0x20000, 0x20000, 0x20000,
  ]);

  // The states of the questions.
  final _blockStates = Uint8List(1);
  final _bucketStates = Uint8List(80);
  final _startStates = Uint8List(16);
  final _growStates = Uint8List(1);

  // What is known about each bucket of a block: how many waves may begin in it, and whether it has any already.
  final _open = Uint8List(16);
  final _hasWaves = Uint8List(16);

  /// A bit for each wave that has just begun in them.
  final _begun = Int32List(16);

  static bool _counts(int step) => step > 0 && step < 0x8000;

  /// Makes all waves of the next length more exact. Returns how many were looked at.
  int readSlice(ZpDecoder zp) {
    final band = _band;
    _band = (band + 1) % 10;
    final isLong = band == 0;
    final step = _steps[band];
    var cost = 1;
    if (isLong ? _longSteps.any(_counts) : _counts(step)) {
      cost = 0;
      final first = _firstBucket[band];
      final count = _firstBucket[band + 1] - first;
      for (var block = 0; block < _blocks; block++) {
        cost += _readBlock(zp, block * 64, band, first, count, step);
      }
    }
    if (isLong) {
      for (var i = 0; i < 16; i++) {
        _longSteps[i] >>= 1;
      }
    } else {
      _steps[band] = step >> 1;
    }
    return cost;
  }

  int _readBlock(ZpDecoder zp, int block, int band, int first, int count, int bandStep) {
    final isLong = band == 0;
    var cost = 1;
    var hasAny = false;
    for (var i = 0; i < count; i++) {
      final place = _places[block + first + i];
      if (place == 0 && !isLong) {
        _open[i] = 16;
        _hasWaves[i] = 0;
        continue;
      }
      cost += 16;
      var open = 0, has = 0;
      for (var j = 0; j < 16; j++) {
        if (isLong && !_counts(_longSteps[j])) continue;
        if (place != 0 && _waves[place + j] != 0) {
          has = 1;
        } else {
          open++;
        }
      }
      _open[i] = open;
      _hasWaves[i] = has;
      hasAny |= has == 1;
    }
    // The short waves have one question for all of their buckets, as long as there is nothing in any of them.
    if (count == 16 && !hasAny && zp.decode(_blockStates, 0) == 0) return cost;

    for (var i = 0; i < count; i++) {
      final isAnyNew = _open[i] > 0 && _isAnyNew(zp, block, band, first + i, hasAny: hasAny);
      _begun[i] = isAnyNew ? 1 : 0;
    }
    for (var i = 0; i < count; i++) {
      if (_begun[i] == 0) continue;
      cost += 16;
      _begun[i] = _begin(
        zp,
        block + first + i,
        bandStep,
        _open[i],
        isLong: isLong,
        hasWaves: _hasWaves[i] == 1,
      );
    }
    for (var i = 0; i < count; i++) {
      if (_hasWaves[i] == 0) continue;
      _grow(zp, _places[block + first + i], bandStep, begun: _begun[i], isLong: isLong);
    }
    return cost;
  }

  /// Whether waves begin in a bucket. That is likely if the longer ones at the same place have something in them.
  bool _isAnyNew(ZpDecoder zp, int block, int band, int bucket, {required bool hasAny}) {
    var longer = 0;
    if (band > 0) {
      final place = _places[block + (bucket >> 2)];
      if (place != 0) {
        for (var at = place + (bucket & 3) * 4, end = at + 4; at < end; at++) {
          if (_waves[at] != 0) longer++;
        }
      }
    }
    final state = band * 8 + math.min<int>(3, longer) + (hasAny ? 4 : 0);
    return zp.decode(_bucketStates, state) == 1;
  }

  /// Returns a bit for each of the 16 that has begun.
  int _begin(
    ZpDecoder zp,
    int bucket,
    int bandStep,
    int open, {
    required bool isLong,
    required bool hasWaves,
  }) {
    var left = open;
    var place = _places[bucket];
    var begun = 0;
    for (var i = 0; i < 16; i++) {
      final step = isLong ? _longSteps[i] : bandStep;
      if (isLong && !_counts(step) || place != 0 && _waves[place + i] != 0) continue;
      if (zp.decode(_startStates, math.min(7, left) + (hasWaves ? 8 : 0)) == 1) {
        if (place == 0) place = _places[bucket] = _addBucket();
        final size = step + (step >> 1) - (step >> 3);
        _waves[place + i] = zp.decodePictureBit() == 1 ? -size : size;
        begun |= 1 << i;
        left = 0;
      } else if (left > 0) {
        left--;
      }
    }
    return begun;
  }

  void _grow(ZpDecoder zp, int place, int bandStep, {required int begun, required bool isLong}) {
    for (var i = 0; i < 16; i++) {
      final wave = _waves[place + i];
      final step = isLong ? _longSteps[i] : bandStep;
      if (wave == 0 || begun >> i & 1 == 1 || isLong && !_counts(step)) continue;
      var size = wave.abs();
      final bool isMore;
      if (size <= step * 3) {
        size += step >> 2;
        isMore = zp.decode(_growStates, 0) == 1;
      } else {
        isMore = zp.decodePictureBit() == 1;
      }
      size += (step >> 1) - (isMore ? 0 : step);
      _waves[place + i] = wave < 0 ? -size : size;
    }
  }

  /// A picture with so many waves would be far larger than its file.
  static const _maxWaves = 1 << 25;

  int _addBucket() {
    if (_used == _waves.length) {
      if (_used >= _maxWaves) throw _damaged;
      _waves = Int16List(_used * 2)..setRange(0, _used, _waves);
    }
    final place = _used;
    _used += 16;
    return place;
  }

  /// Adds the waves up. The result has 64 steps for each step of brightness, and begins with the lowest row.
  Int16List draw(int width, int height, int blocksInRow, int halvings) {
    final points = Int16List(width * height);
    final blockSize = 32 >> halvings;
    for (var block = 0; block < _blocks; block++) {
      final left = block % blocksInRow * blockSize;
      final bottom = block ~/ blocksInRow * blockSize;
      for (var bucket = 0; bucket < 64 >> halvings * 2; bucket++) {
        final place = _places[block * 64 + bucket];
        if (place == 0) continue;
        for (var i = 0; i < 16; i++) {
          final wave = _waves[place + i];
          if (wave == 0) continue;
          final x = left + (_columns[bucket * 16 + i] >> halvings);
          final y = bottom + (_columns[(bucket * 16 + i) >> 1] >> halvings);
          if (x < width && y < height) points[y * width + x] = wave;
        }
      }
    }
    for (var apart = blockSize >> 1; apart > 0; apart >>= 1) {
      // First up and down, in which all points of a row can go at the same time, and then to the sides.
      final rows = (height - 1) ~/ apart;
      _add(
        points,
        last: rows,
        between: apart * width,
        times: (width - 1) ~/ apart + 1,
        next: apart,
      );
      final columns = (width - 1) ~/ apart;
      for (var y = 0; y < height; y += apart) {
        _add(points, start: y * width, last: columns, between: apart, times: 1, next: 0);
      }
    }
    return points;
  }

  /// The column of each wave in its square: every second bit of its number, the last one first. The other bits, in the
  /// same way, are its row.
  static final _columns = Uint8List.fromList([
    for (var i = 0; i < 1024; i++)
      (i & 1) << 4 | (i & 4) << 1 | (i & 16) >> 2 | (i & 64) >> 5 | (i & 256) >> 8,
  ]);

  /// Adds waves of one length to the longer ones, along a line of points from [start] to the one with the number [last],
  /// with so many [between] two of them. This is done so many [times], each [next] to the one before.
  static void _add(
    Int16List points, {
    required int last,
    required int between,
    required int times,
    required int next,
    int start = 0,
  }) {
    final far = between * 3;
    for (var k = 0; k <= last; k += 2) {
      var at = start + k * between;
      if (k >= 3 && k + 3 <= last) {
        for (var i = 0; i < times; i++, at += next) {
          final near = points[at - between] + points[at + between];
          points[at] -= (near * 9 - points[at - far] - points[at + far] + 16) >> 5;
        }
      } else {
        for (var i = 0; i < times; i++, at += next) {
          final a = k >= 1 ? points[at - between] : 0;
          final b = k + 1 <= last ? points[at + between] : 0;
          final c = k >= 3 ? points[at - far] : 0;
          final d = k + 3 <= last ? points[at + far] : 0;
          points[at] -= ((a + b) * 9 - c - d + 16) >> 5;
        }
      }
    }
    for (var k = 1; k <= last; k += 2) {
      var at = start + k * between;
      if (k >= 3 && k + 3 <= last) {
        for (var i = 0; i < times; i++, at += next) {
          final near = points[at - between] + points[at + between];
          points[at] += (near * 9 - points[at - far] - points[at + far] + 8) >> 4;
        }
      } else if (k + 1 <= last) {
        for (var i = 0; i < times; i++, at += next) {
          points[at] += (points[at - between] + points[at + between] + 1) >> 1;
        }
      } else {
        for (var i = 0; i < times; i++, at += next) {
          points[at] += points[at - between];
        }
      }
    }
  }
}
