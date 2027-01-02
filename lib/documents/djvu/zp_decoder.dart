import 'dart:typed_data';

import 'package:rooklab/documents/document.dart';

/// Gets one yes or no after the other out of a stream that has far less than one bit for most of them, because it knows
/// how likely each of them was. Everything that is packed in a DjVu file is packed in this way.
///
/// The names of this "Z'-Coder" are those of appendix 3 of the specification. What it leaves open was checked against
/// what DjVuLibre makes of the same files.
final class ZpDecoder {
  ZpDecoder(this._data) {
    _take(16);
  }

  final Uint8List _data;
  int _at = 0;

  /// What was read and is not in [_code] yet: the lowest [_left] bits.
  int _buffer = 0;
  int _left = 0;

  /// The interval that is left goes from [_low] to 0x10000, and [_code] is somewhere in it.
  int _low = 0;
  int _code = 0;

  /// The end of a stream may be left out if it has nothing but ones. More than this was cut off.
  static const _mayLack = 32;

  void _take(int count) {
    if (_left < count) {
      _buffer &= (1 << _left) - 1;
      do {
        if (_at >= _data.length + _mayLack) {
          throw const DocumentException(DocumentProblem.damaged, 'A stream ends too early');
        }
        _buffer = _buffer << 8 | (_at < _data.length ? _data[_at] : 0xFF);
        _at++;
        _left += 8;
      } while (_left < 40);
    }
    _left -= count;
    _code = (_code << count | (_buffer >> _left) & ((1 << count) - 1)) & 0xFFFF;
  }

  /// The next answer to the question whose state is at [index] of [states]. States begin as 0.
  int decode(Uint8List states, int index) {
    final state = states[index];
    final likely = state & 1;
    var split = _low + zpSteps[state];
    if (split < 0x8000 && split <= _code) {
      _low = split;
      return likely;
    }
    final most = 0x6000 + (split + _low >> 2);
    if (split > most) split = most;
    if (split <= _code) {
      if (_low >= zpLimits[state]) states[index] = zpAfterLikely[state];
      _low = split << 1 & 0xFFFF;
      _take(1);
      return likely;
    }
    states[index] = zpAfterUnlikely[state];
    _moveUp(split);
    return likely ^ 1;
  }

  /// The next bit of something where both are equally likely, as `bzz` has it.
  int decodeBit() => _decodeBit(0x8000 + (_low >> 1));

  /// The same for pictures, which split the interval at another place.
  int decodePictureBit() => _decodeBit(0x8000 + (_low * 3 >> 3));

  int _decodeBit(int split) {
    if (split <= _code) {
      _low = split << 1 & 0xFFFF;
      _take(1);
      return 0;
    }
    _moveUp(split);
    return 1;
  }

  /// Goes on with the part of the interval that is below [split], and makes it as large as it can be.
  void _moveUp(int split) {
    _low += 0x10000 - split;
    _code += 0x10000 - split;
    final ones = 16 - (~_low & 0xFFFF).bitLength;
    _low = _low << ones & 0xFFFF;
    _take(ones);
  }
}

/// Table 9 of the specification: how much of the interval the likely answer needs, from where on it changes the state,
/// and the next state after the likely and the unlikely answer. Where the printed table has signs that nobody can
/// read, the same states for the opposite answer say what they are.
const _table =
    '8000 0 84 145,8000 0 3 4,8000 0 4 3,6bbd 10a5 5 1,6bbd 10a5 6 2,5d45 1f28 7 3,5d45 1f28 8 4,51b9 2bd3 9 5,'
    '51b9 2bd3 10 6,4813 36e3 11 7,4813 36e3 12 8,3fd5 408c 13 9,3fd5 408c 14 10,38b1 48fd 15 11,38b1 48fd 16 12,'
    '3275 505d 17 13,3275 505d 18 14,2cfd 56d0 19 15,2cfd 56d0 20 16,2825 5c71 21 17,2825 5c71 22 18,'
    '23ab 615b 23 19,23ab 615b 24 20,1f87 65a5 25 21,1f87 65a5 26 22,1bbb 6962 27 23,1bbb 6962 28 24,'
    '1845 6ca2 29 25,1845 6ca2 30 26,1523 6f74 31 27,1523 6f74 32 28,1253 71e6 33 29,1253 71e6 34 30,'
    'fcf 7404 35 31,fcf 7404 36 32,d95 75d6 37 33,d95 75d6 38 34,b9d 7768 39 35,b9d 7768 40 36,9e3 78c2 41 37,'
    '9e3 78c2 42 38,861 79ea 43 39,861 79ea 44 40,711 7ae7 45 41,711 7ae7 46 42,5f1 7bbe 47 43,5f1 7bbe 48 44,'
    '4f9 7c75 49 45,4f9 7c75 50 46,425 7d0f 51 47,425 7d0f 52 48,371 7d91 53 49,371 7d91 54 50,2d9 7dfe 55 51,'
    '2d9 7dfe 56 52,259 7e5a 57 53,259 7e5a 58 54,1ed 7ea6 59 55,1ed 7ea6 60 56,193 7ee6 61 57,193 7ee6 62 58,'
    '149 7f1a 63 59,149 7f1a 64 60,10b 7f45 65 61,10b 7f45 66 62,d5 7f6b 67 63,d5 7f6b 68 64,a5 7f8d 69 65,'
    'a5 7f8d 70 66,7b 7faa 71 67,7b 7faa 72 68,57 7fc3 73 69,57 7fc3 74 70,3b 7fd7 75 71,3b 7fd7 76 72,'
    '23 7fe7 77 73,23 7fe7 78 74,13 7ff2 79 75,13 7ff2 80 76,7 7ffa 81 77,7 7ffa 82 78,1 7fff 81 79,1 7fff 82 80,'
    '5695 0 9 85,24ee 0 86 226,8000 0 5 6,d30 0 88 176,481a 0 89 143,481 0 90 138,3579 0 91 141,17a 0 92 112,'
    '24ef 0 93 135,7b 0 94 104,1978 0 95 133,28 0 96 100,10ca 0 97 129,d 0 82 98,b5d 0 99 127,34 0 76 72,'
    '78a 0 101 125,a0 0 70 102,50f 0 103 123,117 0 66 60,358 0 105 121,1ea 0 106 110,234 0 107 119,144 0 66 108,'
    '173 0 109 117,234 0 60 54,f5 0 111 115,353 0 56 48,a1 0 69 113,5c5 0 114 134,11a 0 65 59,3cf 0 116 132,'
    '1aa 0 61 55,285 0 118 130,286 0 57 51,1ab 0 120 128,3d3 0 53 47,11a 0 122 126,5c5 0 49 41,ba 0 124 62,'
    '8ad 0 43 37,7a 0 72 66,ccc 0 39 31,1eb 0 60 54,1302 0 33 25,2e6 0 56 50,1b81 0 29 131,45e 0 52 46,'
    '24ef 0 23 17,690 0 48 40,2865 0 23 15,9de 0 42 136,3987 0 137 7,dc8 0 38 32,2c99 0 21 139,10ca 0 140 172,'
    '3b5f 0 15 9,b5d 0 142 170,5695 0 9 85,78a 0 144 168,8000 0 141 248,50f 0 146 166,24ee 0 147 247,'
    '358 0 148 164,d30 0 149 197,234 0 150 162,481 0 151 95,173 0 152 160,17a 0 153 173,f5 0 154 158,'
    '7b 0 155 165,a1 0 70 156,28 0 157 161,11a 0 66 60,d 0 81 159,1aa 0 62 56,34 0 75 71,286 0 58 52,a0 0 69 163,'
    '3d3 0 54 48,117 0 65 59,5c5 0 50 42,1ea 0 167 171,8ad 0 44 38,144 0 65 169,ccc 0 40 32,234 0 59 53,'
    '1302 0 34 26,353 0 55 47,1b81 0 30 174,5c5 0 175 193,24ef 0 24 18,3cf 0 177 191,2b74 0 178 222,'
    '285 0 179 189,201d 0 180 218,1ab 0 181 187,1715 0 182 216,11a 0 183 185,fb7 0 184 214,ba 0 69 61,'
    'a67 0 186 212,1eb 0 59 53,6e7 0 188 210,2e6 0 55 49,496 0 190 208,45e 0 51 45,30d 0 192 206,690 0 47 39,'
    '206 0 194 204,9de 0 41 195,155 0 196 202,dc8 0 37 31,e1 0 198 200,2b74 0 199 243,94 0 72 64,201d 0 201 239,'
    '188 0 62 56,1715 0 203 237,252 0 58 52,fb7 0 205 235,383 0 54 48,a67 0 207 233,547 0 50 44,6e7 0 209 231,'
    '7e2 0 46 38,496 0 211 229,bc0 0 40 34,30d 0 213 227,1178 0 36 28,206 0 215 225,19da 0 30 22,155 0 217 223,'
    '24ef 0 26 16,e1 0 219 221,320e 0 20 220,94 0 71 63,432a 0 14 8,188 0 61 55,447d 0 14 224,252 0 57 51,'
    '5ece 0 8 2,383 0 53 47,8000 0 228 87,547 0 49 43,481a 0 230 246,7e2 0 45 37,3579 0 232 244,bc0 0 39 33,'
    '24ef 0 234 238,1178 0 35 27,1978 0 138 236,19da 0 29 21,2865 0 24 16,24ef 0 25 15,3987 0 240 8,'
    '320e 0 19 241,2c99 0 22 242,432a 0 13 7,3b5f 0 16 10,447d 0 13 245,5695 0 10 2,5ece 0 7 1,8000 0 244 83,'
    '8000 0 249 250,5695 0 10 2,481a 0 89 143,481a 0 230 246';

final _rows = [for (final row in _table.split(',')) row.split(' ')];

/// What the tests pack with has to use the same ones.
final zpSteps = Uint16List.fromList([for (final row in _rows) int.parse(row[0], radix: 16)]);
final zpLimits = Uint16List.fromList([for (final row in _rows) int.parse(row[1], radix: 16)]);
final zpAfterLikely = Uint8List.fromList([for (final row in _rows) int.parse(row[2])]);
final zpAfterUnlikely = Uint8List.fromList([for (final row in _rows) int.parse(row[3])]);
