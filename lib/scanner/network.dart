import 'dart:math' as math;
import 'dart:typed_data';

// The networks that `tool/scanner` trains. `tool/scanner/nets.py` has the same ones, and says what each part is for.
//
// Numbers are kept and multiplied four at a time, so a place in a grid has a multiple of four of them. That is about
// three times as fast as one by one.

/// Numbers for each place of a picture, row by row. Each place has [depth] times four of them.
final class Grid {
  Grid(this.width, this.height, this.depth, this.numbers)
    : assert(numbers.length == width * height * depth, 'There are numbers for each place');

  final int width;
  final int height;
  final int depth;
  final Float32x4List numbers;

  /// Writes other numbers to the same places.
  Grid withNumbers(Float32x4List numbers) =>
      Grid(width, height, numbers.length ~/ (width * height), numbers);

  /// What is in a square of [size] times [size] places around every [stride]th place, one after the other, so that
  /// [Matrix] can go through it. There are zeros outside.
  Grid patches(int size, int stride) {
    final margin = size == stride ? 0 : size ~/ 2;
    final columns = width ~/ stride, rows = height ~/ stride;
    final result = Float32x4List(columns * rows * size * size * depth);
    var target = 0;
    for (var row = 0; row < rows; row++) {
      for (var column = 0; column < columns; column++) {
        for (var y = row * stride - margin; y < row * stride - margin + size; y++) {
          for (var x = column * stride - margin; x < column * stride - margin + size; x++) {
            if (x >= 0 && y >= 0 && x < width && y < height) {
              final source = (y * width + x) * depth;
              for (var i = 0; i < depth; i++) {
                result[target + i] = numbers[source + i];
              }
            }
            target += depth;
          }
        }
      }
    }
    return Grid(columns, rows, size * size * depth, result);
  }

  /// Twice as many places in both directions, with each number four times.
  Grid doubled() {
    final result = Float32x4List(numbers.length * 4);
    var target = 0;
    for (var y = 0; y < 2 * height; y++) {
      for (var x = 0; x < 2 * width; x++) {
        final source = ((y >> 1) * width + (x >> 1)) * depth;
        for (var i = 0; i < depth; i++) {
          result[target++] = numbers[source + i];
        }
      }
    }
    return Grid(2 * width, 2 * height, depth, result);
  }

  /// Adds the numbers of a grid of the same size.
  void add(Grid other) {
    for (var i = 0; i < numbers.length; i++) {
      numbers[i] = numbers[i] + other.numbers[i];
    }
  }
}

/// Reads what `tool/scanner/export.py` has written.
final class Weights {
  Weights(this._data);

  final ByteData _data;
  var _position = 0;

  bool get isEmpty => _position == _data.lengthInBytes;

  double _next() {
    if (_position + 4 > _data.lengthInBytes) {
      throw const FormatException('The eyes are not complete');
    }
    _position += 4;
    return _data.getFloat32(_position - 4, Endian.little);
  }

  Float32List numbers(int count) {
    final result = Float32List(count);
    for (var i = 0; i < count; i++) {
      result[i] = _next();
    }
    return result;
  }

  /// A table in which the numbers of each row are small whole ones, times something that belongs to the row.
  Float32List table(int rows, int columns) {
    final result = Float32List(rows * columns);
    for (var row = 0; row < rows; row++) {
      final scale = _next();
      if (_position + columns > _data.lengthInBytes) {
        throw const FormatException('The eyes are not complete');
      }
      for (var column = 0; column < columns; column++) {
        result[row * columns + column] = _data.getInt8(_position++) * scale;
      }
    }
    return result;
  }
}

/// Makes [outputs] numbers out of [inputs] ones, in every place. This is where nearly all of the time goes.
final class Matrix {
  /// With [isActive], what is negative becomes zero.
  Matrix(Weights from, this.inputs, this.outputs, {this.isActive = false})
    : assert(inputs % 4 == 0 && outputs % 4 == 0, 'Four at a time'),
      _weights = _packed(from.table(outputs, inputs), inputs, outputs),
      _bias = Float32x4List.sublistView(from.numbers(outputs));

  final int inputs;
  final int outputs;
  final bool isActive;

  /// For each block of sixteen outputs, and the blocks of four that are left: for each input, its weights.
  final Float32x4List _weights;
  final Float32x4List _bias;

  static Float32x4List _packed(Float32List table, int inputs, int outputs) {
    final result = Float32List(inputs * outputs);
    var target = 0;
    for (var first = 0; first < outputs;) {
      final size = outputs - first >= 16 ? 16 : 4;
      for (var input = 0; input < inputs; input++) {
        for (var output = first; output < first + size; output++) {
          result[target++] = table[output * inputs + input];
        }
      }
      first += size;
    }
    return Float32x4List.sublistView(result);
  }

  /// To look at each number whether it is in its list takes a third of the time. So this looks at the lengths of the
  /// lists once, before it goes through them. Without that, a wrong one would mean numbers from anywhere in the memory.
  @pragma('vm:unsafe:no-bounds-checks')
  Float32x4List call(Float32x4List input) {
    final weights = _weights, bias = _bias;
    final depth = inputs ~/ 4, width = outputs ~/ 4;
    final places = input.length ~/ depth;
    if (input.length != places * depth ||
        weights.length != 4 * depth * width ||
        bias.length != width) {
      throw ArgumentError.value(input.length, 'input', 'Not $inputs numbers for each place');
    }
    final result = Float32x4List(places * width);
    final lowest = Float32x4.splat(isActive ? 0 : double.negativeInfinity);
    for (var place = 0; place < places; place++) {
      final start = place * depth, end = start + depth;
      final target = place * width;
      var w = 0, output = 0;
      for (; output + 4 <= width; output += 4) {
        var sum0 = bias[output], sum1 = bias[output + 1];
        var sum2 = bias[output + 2], sum3 = bias[output + 3];
        for (var i = start; i < end; i++, w += 16) {
          final four = input[i];
          final a = four.shuffle(Float32x4.xxxx), b = four.shuffle(Float32x4.yyyy);
          final c = four.shuffle(Float32x4.zzzz), d = four.shuffle(Float32x4.wwww);
          sum0 +=
              (weights[w] * a + weights[w + 4] * b) + (weights[w + 8] * c + weights[w + 12] * d);
          sum1 +=
              (weights[w + 1] * a + weights[w + 5] * b) +
              (weights[w + 9] * c + weights[w + 13] * d);
          sum2 +=
              (weights[w + 2] * a + weights[w + 6] * b) +
              (weights[w + 10] * c + weights[w + 14] * d);
          sum3 +=
              (weights[w + 3] * a + weights[w + 7] * b) +
              (weights[w + 11] * c + weights[w + 15] * d);
        }
        result[target + output] = sum0.max(lowest);
        result[target + output + 1] = sum1.max(lowest);
        result[target + output + 2] = sum2.max(lowest);
        result[target + output + 3] = sum3.max(lowest);
      }
      for (; output < width; output++) {
        var sum = bias[output];
        for (var i = start; i < end; i++, w += 4) {
          final four = input[i];
          final a = four.shuffle(Float32x4.xxxx), b = four.shuffle(Float32x4.yyyy);
          final c = four.shuffle(Float32x4.zzzz), d = four.shuffle(Float32x4.wwww);
          sum += (weights[w] * a + weights[w + 1] * b) + (weights[w + 2] * c + weights[w + 3] * d);
        }
        result[target + output] = sum.max(lowest);
      }
    }
    return result;
  }
}

/// Makes a picture smaller, and looks at the places that become one together.
final class _Step {
  _Step(Weights from, int inputs, int outputs, this.size, this.stride)
    : _matrix = Matrix(from, inputs * size * size, outputs, isActive: true);

  final int size;
  final int stride;
  final Matrix _matrix;

  Grid call(Grid grid) {
    final patches = grid.patches(size, stride);
    return patches.withNumbers(_matrix(patches.numbers));
  }
}

/// Looks around in a square of [size] places, for each of the numbers on its own.
final class _Around {
  _Around(Weights from, int width, this.size)
    : _weights = _turned(from.table(width, size * size), width, size * size),
      _bias = Float32x4List.sublistView(from.numbers(width));

  final int size;
  final Float32x4List _weights;
  final Float32x4List _bias;

  static Float32x4List _turned(Float32List table, int width, int count) =>
      Float32x4List.sublistView(
        Float32List.fromList([
          for (var place = 0; place < count; place++)
            for (var i = 0; i < width; i++) table[i * count + place],
        ]),
      );

  Float32x4List call(Grid grid) {
    final Grid(:width, :height, :depth, :numbers) = grid;
    // With zeros around the picture, nobody has to ask whether a place is in it.
    final margin = size ~/ 2, line = (width + 2 * margin) * depth;
    final wide = Float32x4List(line * (height + 2 * margin));
    for (var y = 0; y < height; y++) {
      final target = (y + margin) * line + margin * depth;
      wide.setRange(target, target + width * depth, numbers, y * width * depth);
    }
    final result = Float32x4List(numbers.length);
    var target = 0;
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final corner = y * line + x * depth;
        for (var i = 0; i < depth; i++) {
          var sum = _bias[i];
          var w = i;
          for (var row = corner + i; row < corner + i + size * line; row += line) {
            for (var place = row; place < row + size * depth; place += depth) {
              sum = sum + wide[place] * _weights[w];
              w += depth;
            }
          }
          result[target++] = sum;
        }
      }
    }
    return result;
  }
}

/// Looks around for each number, and then at all numbers in each place. What comes out is added to what went in.
final class _Mix {
  _Mix(Weights from, int width, int size)
    : _around = _Around(from, width, size),
      _widen = Matrix(from, width, 2 * width, isActive: true),
      _narrow = Matrix(from, 2 * width, width);

  final _Around _around;
  final Matrix _widen;
  final Matrix _narrow;

  Grid call(Grid grid) => grid.withNumbers(_narrow(_widen(_around(grid))))..add(grid);
}

/// Some layers, one after the other.
final class _Chain {
  _Chain(this._layers);

  final List<Grid Function(Grid)> _layers;

  Grid call(Grid grid) => _layers.fold(grid, (grid, layer) => layer(grid));
}

/// Says for every place of 8 x 8 pixels whether the middle of a board is there, and where its corners are.
final class FindNetwork {
  FindNetwork(Weights from)
    : _start = _Chain([
        _Step(from, 4, 16, 3, 2).call,
        _Step(from, 16, 32, 2, 2).call,
        _Mix(from, 32, 3).call,
        _Step(from, 32, 64, 2, 2).call,
        for (var i = 0; i < 3; i++) _Mix(from, 64, 3).call,
      ]),
      _down16 = _Chain([
        _Step(from, 64, 96, 2, 2).call,
        for (var i = 0; i < 3; i++) _Mix(from, 96, 5).call,
      ]),
      _down32 = _Chain([
        _Step(from, 96, 128, 2, 2).call,
        for (var i = 0; i < 4; i++) _Mix(from, 128, 7).call,
      ]),
      _up16 = Matrix(from, 128, 96),
      _mix16 = _Mix(from, 96, 5),
      _up8 = Matrix(from, 96, 64),
      _mix8 = _Chain([_Mix(from, 64, 5).call, _Mix(from, 64, 5).call]),
      _out = Matrix(from, 64, _places);

  /// Whether there is a middle, eight numbers for the corners, and three that mean nothing.
  static const _places = 12;

  final _Chain _start;
  final _Chain _down16;
  final _Chain _down32;
  final Matrix _up16;
  final _Mix _mix16;
  final Matrix _up8;
  final _Chain _mix8;
  final Matrix _out;

  /// The sides of [picture], which has the colours of each pixel from 0 to 255, must be multiples of 32.
  Grid call(Grid picture) {
    final scale = Float32x4.splat(1 / 64), shift = Float32x4(-2, -2, -2, 0);
    final eighth = _start(
      picture.withNumbers(
        Float32x4List.fromList([for (final pixel in picture.numbers) pixel * scale + shift]),
      ),
    );
    final sixteenth = _down16(eighth);
    final smallest = _down32(sixteenth);
    sixteenth.add(smallest.withNumbers(_up16(smallest.numbers)).doubled());
    final middle = _mix16(sixteenth);
    eighth.add(middle.withNumbers(_up8(middle.numbers)).doubled());
    final last = _mix8(eighth);
    return last.withNumbers(_out(last.numbers));
  }
}

/// Says how far the corners of a board are from where somebody thought that they are, in squares.
final class StraightenNetwork {
  StraightenNetwork(Weights from)
    : _body = _Chain([
        _Step(from, 4, 16, 3, 2).call,
        _Step(from, 16, 32, 2, 2).call,
        for (var i = 0; i < 2; i++) _Mix(from, 32, 3).call,
        _Step(from, 32, 64, 2, 2).call,
        for (var i = 0; i < 3; i++) _Mix(from, 64, 5).call,
        _Step(from, 64, 96, 2, 2).call,
        for (var i = 0; i < 3; i++) _Mix(from, 96, 5).call,
        _Step(from, 96, 16, 1, 1).call,
      ]),
      _out = Matrix(from, 1600, 8);

  final _Chain _body;
  final Matrix _out;

  /// Eight numbers: across and down, for each corner.
  Float32List call(Grid picture) => Float32List.sublistView(_out(_body(_even(picture)).numbers));
}

/// What the last network says about a board. All of these are scores: a higher one is more likely.
typedef BoardScores = ({
  /// For each square from the top left, thirteen for what can be on it, and one for whether it is marked.
  Float32List squares,

  /// That Black is at the bottom, that the picture is turned by 0, 1, 2 or 3 quarters, and that it is a board.
  Float32List board,

  /// What the network has of each square before the squares look at each other. Pieces that look alike have about the same
  /// there.
  Float32x4List shapes,
});

/// Says what is on each square, and what kind of board it is.
final class ReadNetwork {
  ReadNetwork(Weights from)
    : _body = _Chain([
        _Step(from, 4, 16, 3, 2).call,
        _Step(from, 16, 32, 2, 2).call,
        for (var i = 0; i < 2; i++) _Mix(from, 32, 3).call,
        _Step(from, 32, 80, 2, 2).call,
        for (var i = 0; i < 3; i++) _Mix(from, 80, 3).call,
        _Step(from, 80, 160, 2, 2).call,
        for (var i = 0; i < 4; i++) _Mix(from, 160, 3).call,
        _Step(from, 160, _width, 2, 2).call,
        _Mix(from, _width, 3).call,
      ]),
      _places = Float32x4List.sublistView(from.numbers(_side * _side * _width)),
      _attend = [_Attend(from, _width, 7), _Attend(from, _width, 7)],
      _norm = _Norm(from, _width),
      _squares = Matrix(from, _width, _squareScores),
      _board = Matrix(from, _width, 8);

  static const _width = 224;
  static const _squareScores = 16;

  /// The squares of the board, and one more on each side.
  static const _side = 10;

  final _Chain _body;
  final Float32x4List _places;
  final List<_Attend> _attend;
  final _Norm _norm;
  final Matrix _squares;
  final Matrix _board;

  BoardScores call(Grid picture) {
    var squares = _body(_even(picture));
    final shapes = Float32x4List.fromList([
      for (var row = 1; row < _side - 1; row++)
        ...squares.numbers.getRange(
          (row * _side + 1) * squares.depth,
          ((row + 1) * _side - 1) * squares.depth,
        ),
    ]);
    squares.add(squares.withNumbers(_places));
    for (final layer in _attend) {
      squares = layer(squares);
    }
    final numbers = _norm(squares.numbers);
    final mean = Float32x4List(_width ~/ 4);
    for (var i = 0; i < numbers.length; i++) {
      mean[i % mean.length] = mean[i % mean.length] + numbers[i].scale(1 / (_side * _side));
    }
    final all = Float32List.sublistView(_squares(numbers));
    return (
      squares: Float32List.fromList([
        for (var row = 1; row < _side - 1; row++)
          for (var column = 1; column < _side - 1; column++)
            for (var i = 0; i < 14; i++) all[(row * _side + column) * _squareScores + i],
      ]),
      board: Float32List.sublistView(_board(mean)).sublist(0, 6),
      shapes: shapes,
    );
  }
}

/// Lets every square look at all others: what stands there says a lot about what the shapes mean.
final class _Attend {
  _Attend(Weights from, this._width, this._heads)
    : _norm1 = _Norm(from, _width),
      _norm2 = _Norm(from, _width),
      _ask = Matrix(from, _width, 3 * _width),
      _join = Matrix(from, _width, _width),
      _widen = Matrix(from, _width, 2 * _width, isActive: true),
      _narrow = Matrix(from, 2 * _width, _width);

  final int _width;
  final int _heads;
  final _Norm _norm1;
  final _Norm _norm2;
  final Matrix _ask;
  final Matrix _join;
  final Matrix _widen;
  final Matrix _narrow;

  Grid call(Grid squares) {
    final seen = squares.withNumbers(_join(_look(_ask(_norm1(squares.numbers)))))..add(squares);
    return seen.withNumbers(_narrow(_widen(_norm2(seen.numbers))))..add(seen);
  }

  /// [all] has for each square what it asks, what it answers to, and what it has to say.
  Float32x4List _look(Float32x4List all) {
    final depth = _width ~/ 4, part = depth ~/ _heads;
    final count = all.length ~/ (3 * depth);
    final result = Float32x4List(count * depth);
    final weights = Float32List(count);
    final scale = 1 / math.sqrt(_width / _heads);
    for (var head = 0; head < _heads; head++) {
      for (var square = 0; square < count; square++) {
        final asks = square * 3 * depth + head * part;
        var highest = double.negativeInfinity;
        for (var other = 0; other < count; other++) {
          final answers = other * 3 * depth + depth + head * part;
          var sum = Float32x4.zero();
          for (var i = 0; i < part; i++) {
            sum = sum + all[asks + i] * all[answers + i];
          }
          final score = (sum.x + sum.y + sum.z + sum.w) * scale;
          weights[other] = score;
          if (score > highest) highest = score;
        }
        var total = 0.0;
        for (var other = 0; other < count; other++) {
          total += weights[other] = math.exp(weights[other] - highest);
        }
        final target = square * depth + head * part;
        for (var other = 0; other < count; other++) {
          final weight = Float32x4.splat(weights[other] / total);
          final says = other * 3 * depth + 2 * depth + head * part;
          for (var i = 0; i < part; i++) {
            result[target + i] = result[target + i] + all[says + i] * weight;
          }
        }
      }
    }
    return result;
  }
}

/// Brings the numbers of each square to a mean of zero and a spread of one, and then to what was learnt.
final class _Norm {
  _Norm(Weights from, this._width) : _scale = from.numbers(_width), _shift = from.numbers(_width);

  final int _width;
  final Float32List _scale;
  final Float32List _shift;

  Float32x4List call(Float32x4List numbers) {
    final input = Float32List.sublistView(numbers);
    final result = Float32List(input.length);
    for (var start = 0; start < input.length; start += _width) {
      final (:mean, :spread) = _meanAndSpread(input, start, start + _width);
      final factor = 1 / math.sqrt(spread * spread + 1e-5);
      for (var i = 0; i < _width; i++) {
        result[start + i] = (input[start + i] - mean) * factor * _scale[i] + _shift[i];
      }
    }
    return Float32x4List.sublistView(result);
  }
}

({double mean, double spread}) _meanAndSpread(Float32List numbers, int start, int end) {
  var sum = 0.0;
  for (var i = start; i < end; i++) {
    sum += numbers[i];
  }
  final mean = sum / (end - start);
  var squares = 0.0;
  for (var i = start; i < end; i++) {
    squares += (numbers[i] - mean) * (numbers[i] - mean);
  }
  return (mean: mean, spread: math.sqrt(squares / (end - start)));
}

/// Brings dark and pale pictures to the same brightness and contrast.
Grid _even(Grid picture) {
  final colours = Float32List(picture.numbers.length * 3);
  for (var i = 0; i < picture.numbers.length; i++) {
    final pixel = picture.numbers[i];
    colours[3 * i] = pixel.x;
    colours[3 * i + 1] = pixel.y;
    colours[3 * i + 2] = pixel.z;
  }
  final (:mean, :spread) = _meanAndSpread(colours, 0, colours.length);
  final shift = Float32x4(-mean, -mean, -mean, 0), scale = Float32x4.splat(1 / (spread + 8));
  return picture.withNumbers(
    Float32x4List.fromList([for (final pixel in picture.numbers) (pixel + shift) * scale]),
  );
}
