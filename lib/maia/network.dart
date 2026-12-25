// SPDX-License-Identifier: AGPL-3.0-only
//
// Follows the network of Maia-3 by the CSSLab of the University of Toronto, which is under the AGPL-3.0:
// https://github.com/CSSLab/maia3/blob/main/maia3/models.py
import 'dart:math' as math;
import 'dart:typed_data';

/// How many positions the network looks at: the current one, and those before it.
const historyLength = 8;

/// What can be on a square: one of six pieces of either side.
const pieceKinds = 12;

const _squares = 64;
const _width = 256;
const _heads = 8;
const _headWidth = _width ~/ _heads;
const _innerWidth = 512;
const _ratingWidth = 128;
const _inputWidth = historyLength * pieceKinds + 2 * _ratingWidth;

/// How many numbers the pattern of each head is made from.
const _patternWidth = 64;

/// The network behind Maia-3, in its version with 5 million parameters. It knows nothing of chess: it gets
/// what is on the squares, and says how much it expects each pair of squares to be the next move.
///
/// This is a transformer in which each square is a token. Rather than their place on the board, the
/// squares get a bias on whom to pay attention to, which each layer makes from what is on the board.
///
/// It works through the layers once, which is about 300 million multiplications, four at a time.
final class MaiaNetwork {
  MaiaNetwork._(_Numbers from)
    : _at5000 = from.take(_ratingWidth),
      _at0 = from.take(_ratingWidth),
      _embed = _Linear(from, _inputWidth, _width),
      _patterns = from.take(_patternWidth * _squares * _squares),
      _layers = [for (var i = 0; i < 8; i++) _Layer(from)],
      _norm = _LayerNorm(from, _width),
      _from = _Linear(from, _width, _width, hasBias: false),
      _to = _Linear(from, _width, _width, hasBias: false),
      _promotion = _Linear(from, _width, 4, hasBias: false) {
    if (!from.isEmpty) throw const FormatException('This is not the network that was expected');
  }

  /// Reads what `tool/convert_maia.py` writes.
  factory MaiaNetwork.read(ByteData data) => MaiaNetwork._(_Numbers(data));

  /// What stands for a rating of 5000, and of 0. Any other is in between.
  final Float32List _at5000;
  final Float32List _at0;

  final _Linear _embed;
  final Float32List _patterns;
  final List<_Layer> _layers;
  final _LayerNorm _norm;
  final _Linear _from;
  final _Linear _to;
  final _Linear _promotion;

  /// Looks at a position. [pieces] has a one for each piece, at `(square * historyLength + time) *
  /// pieceKinds + kind`, and otherwise zeros.
  MoveScores look(Float32List pieces, {required int rating, required int opponentRating}) {
    final input = Float32List(_squares * _inputWidth);
    const board = historyLength * pieceKinds;
    for (var square = 0; square < _squares; square++) {
      final start = square * _inputWidth;
      input.setRange(start, start + board, pieces, square * board);
      _writeRating(input, start + board, rating);
      _writeRating(input, start + board + _ratingWidth, opponentRating);
    }
    var state = _embed(input);
    for (final layer in _layers) {
      state = layer(state, _patterns);
    }
    _norm(state);
    final to = _to(state);
    return MoveScores._(_from(state), to, _promotion(to));
  }

  void _writeRating(Float32List output, int start, int rating) {
    // The original calls these "low" and "high" the other way round, but this is what it does.
    final part = rating.clamp(0, 5000) / 5000;
    for (var i = 0; i < _ratingWidth; i++) {
      output[start + i] = part * _at5000[i] + (1 - part) * _at0[i];
    }
  }
}

/// What the network thinks of each move. Higher is more likely.
final class MoveScores {
  MoveScores._(this._from, this._to, this._promotion);

  final Float32List _from;
  final Float32List _to;
  final Float32List _promotion;

  /// The score of a move between two squares. When a pawn is promoted, [promotion] is 0 for a queen, 1 for
  /// a rook, 2 for a bishop and 3 for a knight.
  double of(int from, int to, [int? promotion]) {
    var sum = 0.0;
    for (var i = 0; i < _width; i++) {
      sum += _from[from * _width + i] * _to[to * _width + i];
    }
    final scale = math.sqrt(_width);
    return sum / scale + (promotion == null ? 0 : _promotion[to * 4 + promotion] * scale);
  }
}

/// Reads numbers in half precision, one after the other.
class _Numbers {
  _Numbers(this._data);

  final ByteData _data;
  var _position = 0;

  bool get isEmpty => _position == _data.lengthInBytes;

  Float32List take(int count) {
    if (_position + count * 2 > _data.lengthInBytes) {
      throw const FormatException('The network is not complete');
    }
    final numbers = Float32List(count);
    for (var i = 0; i < count; i++) {
      numbers[i] = _fromHalf(_data.getUint16(_position, Endian.little));
      _position += 2;
    }
    return numbers;
  }

  static final _powers = [for (var i = 0; i < 32; i++) math.pow(2, i - 25).toDouble()];

  static double _fromHalf(int bits) {
    final exponent = (bits >> 10) & 0x1f;
    final fraction = bits & 0x3ff;
    final size = exponent == 0 ? fraction * _powers[1] : (fraction + 0x400) * _powers[exponent];
    return bits & 0x8000 == 0 ? size : -size;
  }
}

/// Multiplies rows of numbers with a matrix.
class _Linear {
  _Linear(_Numbers from, this.inputs, this.outputs, {bool hasBias = true})
    : _weights = from.take(inputs * outputs),
      _bias = hasBias ? from.take(outputs) : null;

  final int inputs;

  /// A multiple of four.
  final int outputs;

  /// One row for each input.
  final Float32List _weights;
  final Float32List? _bias;

  Float32List call(Float32List input) {
    final rows = input.length ~/ inputs;
    final result = Float32List(rows * outputs);
    if (_bias case final bias?) {
      for (var row = 0; row < rows; row++) {
        result.setRange(row * outputs, (row + 1) * outputs, bias);
      }
    }
    _multiplyAdd(input, rows, inputs, _weights, outputs, result);
    return result;
  }
}

/// Adds the product of [a], which has [rows] times [inner] numbers, and [b], which has [inner] times
/// [columns], to [result]. [columns] must be a multiple of four.
///
/// Going through whole rows of [b] is what makes this fast: they are next to each other in memory, and the
/// processor handles four numbers at once.
void _multiplyAdd(
  Float32List a,
  int rows,
  int inner,
  Float32List b,
  int columns,
  Float32List result,
) {
  final b4 = Float32x4List.sublistView(b);
  final result4 = Float32x4List.sublistView(result);
  final width = columns ~/ 4;
  for (var row = 0; row < rows; row++) {
    final start = row * inner;
    final target = row * width;
    for (var k = 0; k < inner; k += 4) {
      final a0 = a[start + k], a1 = a[start + k + 1], a2 = a[start + k + 2], a3 = a[start + k + 3];
      // Most squares are empty.
      if (a0 == 0 && a1 == 0 && a2 == 0 && a3 == 0) continue;
      final f0 = Float32x4.splat(a0), f1 = Float32x4.splat(a1);
      final f2 = Float32x4.splat(a2), f3 = Float32x4.splat(a3);
      final b0 = k * width, b1 = b0 + width, b2 = b1 + width, b3 = b2 + width;
      for (var i = 0; i < width; i++) {
        result4[target + i] =
            result4[target + i] +
            (b4[b0 + i] * f0 + b4[b1 + i] * f1) +
            (b4[b2 + i] * f2 + b4[b3 + i] * f3);
      }
    }
  }
}

class _Layer {
  _Layer(_Numbers from)
    : _queriesKeysValues = _Linear(from, _width, 3 * _width, hasBias: false),
      _joinHeads = _Linear(from, _width, _width, hasBias: false),
      _summarise = _Linear(from, _width, 64),
      _summaryNorm = _LayerNorm(from, 64),
      _choosePatterns = _Linear(from, 64, _heads * _patternWidth),
      _patternNorm = _LayerNorm(from, _heads * _patternWidth),
      _norm1 = from.take(_width),
      _widen = _Linear(from, _width, _innerWidth),
      _narrow = _Linear(from, _innerWidth, _width),
      _norm2 = from.take(_width);

  final _Linear _queriesKeysValues;
  final _Linear _joinHeads;
  final _Linear _summarise;
  final _LayerNorm _summaryNorm;
  final _Linear _choosePatterns;
  final _LayerNorm _patternNorm;
  final Float32List _norm1;
  final _Linear _widen;
  final _Linear _narrow;
  final Float32List _norm2;

  Float32List call(Float32List state, Float32List patterns) {
    final attended = _addAndNormalise(_attend(state, patterns), state, _norm1);
    return _addAndNormalise(_narrow(_gelu(_widen(attended))), attended, _norm2);
  }

  /// Lets every square take in something of the squares that matter to it.
  Float32List _attend(Float32List state, Float32List patterns) {
    final bias = _biasFor(state, patterns);
    final all = _queriesKeysValues(state);
    final joined = Float32List(_squares * _width);
    final queries = Float32List(_squares * _headWidth);
    // Turned around, with a row for each number rather than for each square.
    final keys = Float32List(_headWidth * _squares);
    final values = Float32List(_squares * _headWidth);
    final result = Float32List(_squares * _headWidth);
    final scale = 1 / math.sqrt(_headWidth);

    for (var head = 0; head < _heads; head++) {
      for (var square = 0; square < _squares; square++) {
        final start = square * 3 * _width + head * _headWidth;
        for (var i = 0; i < _headWidth; i++) {
          queries[square * _headWidth + i] = all[start + i] * scale;
          keys[i * _squares + square] = all[start + _width + i];
          values[square * _headWidth + i] = all[start + 2 * _width + i];
        }
      }
      const size = _squares * _squares;
      final weights = Float32List.sublistView(bias, head * size, (head + 1) * size);
      _multiplyAdd(queries, _squares, _headWidth, keys, _squares, weights);
      _softmaxRows(weights);
      result.fillRange(0, result.length, 0);
      _multiplyAdd(weights, _squares, _squares, values, _headWidth, result);
      for (var square = 0; square < _squares; square++) {
        final start = square * _width + head * _headWidth;
        joined.setRange(start, start + _headWidth, result, square * _headWidth);
      }
    }
    return _joinHeads(joined);
  }

  /// How much each square should look at each other, for each head, before looking at what is on them.
  Float32List _biasFor(Float32List state, Float32List patterns) {
    final mean = Float32List(_width);
    for (var i = 0; i < _width; i++) {
      var sum = 0.0;
      for (var square = 0; square < _squares; square++) {
        sum += state[square * _width + i];
      }
      mean[i] = sum / _squares;
    }
    final summary = _gelu(_summarise(mean));
    _summaryNorm(summary);
    final chosen = _gelu(_choosePatterns(summary));
    _patternNorm(chosen);
    final bias = Float32List(_heads * _squares * _squares);
    _multiplyAdd(chosen, _heads, _patternWidth, patterns, _squares * _squares, bias);
    return bias;
  }
}

/// Brings each row to a mean of zero and a spread of one, and then to what was learnt.
class _LayerNorm {
  _LayerNorm(_Numbers from, this._size) : _scale = from.take(_size), _shift = from.take(_size);

  final int _size;
  final Float32List _scale;
  final Float32List _shift;

  void call(Float32List rows) {
    for (var start = 0; start < rows.length; start += _size) {
      var sum = 0.0;
      for (var i = 0; i < _size; i++) {
        sum += rows[start + i];
      }
      final mean = sum / _size;
      var squares = 0.0;
      for (var i = 0; i < _size; i++) {
        final difference = rows[start + i] - mean;
        squares += difference * difference;
      }
      final factor = 1 / math.sqrt(squares / _size + 1e-5);
      for (var i = 0; i < _size; i++) {
        rows[start + i] = (rows[start + i] - mean) * factor * _scale[i] + _shift[i];
      }
    }
  }
}

/// Adds [other] to [rows], and brings the size of each row to what was learnt. Changes [rows].
Float32List _addAndNormalise(Float32List rows, Float32List other, Float32List scale) {
  for (var start = 0; start < rows.length; start += _width) {
    var squares = 0.0;
    for (var i = start; i < start + _width; i++) {
      final sum = rows[i] + other[i];
      rows[i] = sum;
      squares += sum * sum;
    }
    final factor = 1 / math.sqrt(squares / _width + 1.1920929e-7);
    for (var i = 0; i < _width; i++) {
      rows[start + i] = rows[start + i] * factor * scale[i];
    }
  }
  return rows;
}

/// Turns each row of 64 numbers into parts of one.
void _softmaxRows(Float32List rows) {
  for (var start = 0; start < rows.length; start += _squares) {
    var highest = double.negativeInfinity;
    for (var i = start; i < start + _squares; i++) {
      highest = math.max(highest, rows[i]);
    }
    var sum = 0.0;
    for (var i = start; i < start + _squares; i++) {
      sum += rows[i] = math.exp(rows[i] - highest);
    }
    for (var i = start; i < start + _squares; i++) {
      rows[i] /= sum;
    }
  }
}

/// A smooth version of leaving out what is negative. Changes [numbers].
Float32List _gelu(Float32List numbers) {
  for (var i = 0; i < numbers.length; i++) {
    final x = numbers[i];
    numbers[i] = 0.5 * x * (1 + _erf(x * math.sqrt1_2));
  }
  return numbers;
}

/// The error function, by formula 7.1.26 of Abramowitz and Stegun, which is off by at most 0.00000015.
double _erf(double x) {
  final t = 1 / (1 + 0.3275911 * x.abs());
  final result =
      1 -
      ((((1.061405429 * t - 1.453152027) * t + 1.421413741) * t - 0.284496736) * t + 0.254829592) *
          t *
          math.exp(-x * x);
  return x < 0 ? -result : result;
}
