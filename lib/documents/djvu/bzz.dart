import 'dart:math' as math;
import 'dart:typed_data';

import 'package:rooklab/documents/djvu/zp_decoder.dart';
import 'package:rooklab/documents/document.dart';

/// Far more than the contents of a book or the words of a page have.
const _maxLength = 8 * 1024 * 1024;

/// No program makes larger ones.
const _maxBlock = 4 * 1024 * 1024;

/// Unpacks what was [packed] with `bzz`, as the texts in a DjVu file are: appendix 4 of its specification.
Uint8List unpackBzz(Uint8List packed) {
  final reader = _BzzReader(packed);
  final blocks = BytesBuilder();
  for (var block = reader.readBlock(); block != null; block = reader.readBlock()) {
    blocks.add(block);
    if (blocks.length > _maxLength) throw _damaged;
  }
  return blocks.takeBytes();
}

const _damaged = DocumentException(DocumentProblem.damaged, 'A text is not packed as it should be');

final class _BzzReader {
  _BzzReader(Uint8List packed) : _zp = ZpDecoder(packed);

  final ZpDecoder _zp;
  final _states = Uint8List(262);

  bool _ask(int state) => _zp.decode(_states, state) == 1;

  /// A number of so many [bits], with a state for each of its beginnings.
  int _readNumber(int firstState, int bits) {
    var number = 1;
    for (var i = 0; i < bits; i++) {
      number = number << 1 | _zp.decode(_states, firstState + number - 1);
    }
    return number - (1 << bits);
  }

  /// How far at the front of the list the next letter is. The last possible number is the end of the block.
  int _readPlace(int previous) {
    final after = math.min(previous, 2);
    if (_ask(after)) return 0;
    if (_ask(3 + after)) return 1;
    for (var bits = 1, state = 6; bits < 8; bits++) {
      if (_ask(state)) return (1 << bits) + _readNumber(state + 1, bits);
      state += 1 << bits;
    }
    return 256;
  }

  /// Null after the last one.
  Uint8List? readBlock() {
    var length = 0;
    for (var i = 0; i < 24; i++) {
      length = length << 1 | _zp.decodeBit();
    }
    if (length == 0) return null;
    if (length > _maxBlock) throw _damaged;
    final haste = _zp.decodeBit() == 0 ? 0 : 1 + _zp.decodeBit();

    // Letters that were there a moment ago are at the front.
    final front = Uint8List.fromList([for (var i = 0; i < 256; i++) i]);
    final often = List.filled(4, 0);
    var weight = 4;
    final letters = Uint8List(length);
    var end = -1;
    for (var i = 0, place = 3; i < length; i++) {
      place = _readPlace(place);
      if (place == 256) {
        end = i;
        continue;
      }
      final letter = letters[i] = front[place];
      weight += weight >> haste;
      if (weight > 0x10000000) {
        weight >>= 24;
        for (var j = 0; j < 4; j++) {
          often[j] >>= 24;
        }
      }
      final count = weight + (place < 4 ? often[place] : 0);
      var to = place;
      for (; to > 3; to--) {
        front[to] = front[to - 1];
      }
      for (; to > 0 && count >= often[to - 1]; to--) {
        front[to] = front[to - 1];
        often[to] = often[to - 1];
      }
      front[to] = letter;
      often[to] = count;
    }
    if (end < 1) throw _damaged;
    return _sortBack(letters, end);
  }

  /// Undoes the transform of Burrows and Wheeler. It had sorted all ends of the text, and [last] has the letter before
  /// each of them. The one without a letter before it is at [end].
  static Uint8List _sortBack(Uint8List last, int end) {
    final counts = Int32List(256);
    final ranks = Int32List(last.length);
    for (var i = 0; i < last.length; i++) {
      if (i != end) ranks[i] = counts[last[i]]++;
    }
    var first = 1;
    for (var letter = 0; letter < 256; letter++) {
      final count = counts[letter];
      counts[letter] = first;
      first += count;
    }
    final text = Uint8List(last.length - 1);
    var at = 0;
    for (var i = text.length - 1; i >= 0; i--) {
      final letter = text[i] = last[at];
      at = counts[letter] + ranks[at];
    }
    if (at != end) throw _damaged;
    return text;
  }
}
