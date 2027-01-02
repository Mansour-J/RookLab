import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/scanner/network.dart';

/// Weights for a [Matrix]: for each output a scale of one, a whole number for each input, and at the end what is added.
Weights _weights(List<List<int>> rows, List<double> bias) {
  final bytes = BytesBuilder();
  void number(double value) =>
      bytes.add((ByteData(4)..setFloat32(0, value, Endian.little)).buffer.asUint8List());
  for (final row in rows) {
    number(1);
    bytes.add(Int8List.fromList(row).buffer.asUint8List());
  }
  bias.forEach(number);
  return Weights(ByteData.sublistView(bytes.toBytes()));
}

Float32x4List _numbers(List<double> numbers) =>
    Float32x4List.sublistView(Float32List.fromList(numbers));

void main() {
  // The first output is the first input, and so on. Each has one more than the one before it.
  Matrix copying(int count, {bool isActive = false}) => Matrix(
    _weights(
      [
        for (var row = 0; row < count; row++) [for (var i = 0; i < count; i++) i == row ? 1 : 0],
      ],
      [for (var i = 0; i < count; i++) i.toDouble()],
    ),
    count,
    count,
    isActive: isActive,
  );

  test('multiplies the numbers of every place, sixteen outputs or four at a time', () {
    for (final count in [4, 16, 20]) {
      final input = [for (var i = 0; i < 3 * count; i++) i.isEven ? i * 1.0 : -i * 1.0];
      final expected = [for (final (i, it) in input.indexed) it + i % count];
      expect(Float32List.sublistView(copying(count)(_numbers(input))), expected);
      expect(Float32List.sublistView(copying(count, isActive: true)(_numbers(input))), [
        for (final it in expected) it < 0 ? 0 : it,
      ]);
    }
  });

  test('does not touch numbers that do not fit', () {
    expect(copying(8)(Float32x4List(0)), isEmpty);
    expect(copying(8)(Float32x4List(4)), hasLength(4));
    for (final length in [1, 3, 5]) {
      expect(() => copying(8)(Float32x4List(length)), throwsArgumentError);
    }
  });
}
