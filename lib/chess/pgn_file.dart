import 'dart:convert';
import 'dart:typed_data';

/// One game of a PGN file, as text.
///
/// [pgn] has the tags in the right form, whatever they looked like in the file, and the rest as it was.
typedef PgnPart = ({Map<String, String> tags, String pgn});

/// The text in a PGN file, whatever it was written with.
///
/// PGN files are in UTF-8 these days. The standard is older, and asks for Latin-1. Books often come from
/// Windows programs, which write the characters of the country they are used in.
String decodePgn(Uint8List bytes) {
  if (bytes.length >= 2) {
    if (bytes[0] == 0xFF && bytes[1] == 0xFE) return _utf16(bytes, Endian.little);
    if (bytes[0] == 0xFE && bytes[1] == 0xFF) return _utf16(bytes, Endian.big);
  }
  try {
    return _withoutMark(utf8.decode(bytes));
  } on FormatException {
    // Files that were put together from others can have a few characters in another encoding.
    if (_isMostlyUtf8(bytes)) return _withoutMark(utf8.decode(bytes, allowMalformed: true));
    final isCyrillic = _isCyrillic(bytes);
    return String.fromCharCodes([
      for (final byte in bytes)
        if (byte < 0x80)
          byte
        else if (isCyrillic && byte >= 0xC0)
          byte + 0x350
        else if (isCyrillic)
          _cyrillic[byte] ?? _windows[byte] ?? byte
        else
          _windows[byte] ?? byte,
    ]);
  }
}

String _withoutMark(String text) => text.startsWith('\uFEFF') ? text.substring(1) : text;

String _utf16(Uint8List bytes, Endian endian) {
  final data = ByteData.sublistView(bytes);
  return String.fromCharCodes([
    for (var i = 2; i + 1 < bytes.length; i += 2) data.getUint16(i, endian),
  ]);
}

/// Whether more of the characters beyond ASCII are right in UTF-8 than wrong.
bool _isMostlyUtf8(Uint8List bytes) {
  var right = 0;
  var wrong = 0;
  for (var i = 0; i < bytes.length; i++) {
    final byte = bytes[i];
    if (byte < 0x80) continue;
    final length = switch (byte) {
      >= 0xC2 && < 0xE0 => 1,
      >= 0xE0 && < 0xF0 => 2,
      >= 0xF0 && < 0xF5 => 3,
      _ => 0,
    };
    var found = 0;
    while (found < length && i + found + 1 < bytes.length && bytes[i + found + 1] >> 6 == 2) {
      found++;
    }
    if (length > 0 && found == length) {
      right++;
      i += length;
    } else {
      wrong++;
    }
  }
  return right > wrong;
}

/// Whether the letters beyond ASCII make up whole words. In the languages of western Europe they stand
/// alone between others.
bool _isCyrillic(Uint8List bytes) {
  var together = 0;
  var alone = 0;
  for (var i = 0; i < bytes.length; i++) {
    if (bytes[i] < 0xC0) continue;
    var end = i;
    while (end + 1 < bytes.length && bytes[end + 1] >= 0xC0) {
      end++;
    }
    end - i >= 2 ? together += end - i + 1 : alone += end - i + 1;
    i = end;
  }
  return together > alone;
}

/// What Windows-1252 has where Latin-1 has nothing that can be seen.
const _windows = {
  ...{0x80: 0x20AC, 0x82: 0x201A, 0x83: 0x0192, 0x84: 0x201E, 0x85: 0x2026, 0x86: 0x2020},
  ...{0x87: 0x2021, 0x88: 0x02C6, 0x89: 0x2030, 0x8A: 0x0160, 0x8B: 0x2039, 0x8C: 0x0152},
  ...{0x8E: 0x017D, 0x91: 0x2018, 0x92: 0x2019, 0x93: 0x201C, 0x94: 0x201D, 0x95: 0x2022},
  ...{0x96: 0x2013, 0x97: 0x2014, 0x98: 0x02DC, 0x99: 0x2122, 0x9A: 0x0161, 0x9B: 0x203A},
  ...{0x9C: 0x0153, 0x9E: 0x017E, 0x9F: 0x0178},
};

/// Where Windows-1251 differs from Windows-1252, apart from the letters from 0xC0 on.
const _cyrillic = {
  ...{0xA8: 0x0401, 0xB8: 0x0451, 0xB9: 0x2116, 0xAA: 0x0404, 0xBA: 0x0454, 0xAF: 0x0407},
  ...{0xBF: 0x0457, 0xB2: 0x0406, 0xB3: 0x0456, 0xA5: 0x0490, 0xB4: 0x0491},
};

final _line = RegExp(r'[^\n]*\n?');
final _tagLine = RegExp(r'^\s*\[\s*([A-Za-z0-9][\w+#=:-]*)\s+"(.*)"\s*\]\s*$');
final _tag = RegExp(r'\[\s*([A-Za-z0-9][\w+#=:-]*)\s+"((?:[^"\\]|\\.)*)"\s*\]');
final _tagStart = RegExp(r'^\s*\[\s*[A-Za-z0-9][\w+#=:-]*\s+"');

/// The first tag of a game, in all files that people make. Nobody writes it in a comment.
final _firstTag = RegExp(r'^\[Event\s+".*"\s*\]\s*$');

/// Splits a PGN file with any number of games, one after the other, so that a caller can do other things
/// in between.
///
/// What is wrong in one game does no harm to the others. So a comment that never ends does not swallow the
/// rest of the file, and neither does a tag with quotation marks in it.
Iterable<PgnPart> splitPgn(String text) sync* {
  var tags = <String, String>{};
  final moves = StringBuffer();
  var hasMoves = false;
  var isInComment = false;

  PgnPart take() {
    if (isInComment) moves.write(' }');
    final part = (tags: tags, pgn: '${_writeTags(tags)}\n${'$moves'.trim()}\n');
    tags = {};
    moves.clear();
    hasMoves = isInComment = false;
    return part;
  }

  // Old Macs ended lines with a carriage return.
  final lines = text.contains('\r') ? text.replaceAll('\r\n', '\n').replaceAll('\r', '\n') : text;
  for (final match in _line.allMatches(lines)) {
    final line = match[0]!;
    if (line.isEmpty) continue;
    if (isInComment ? _firstTag.hasMatch(line) : _tagStart.hasMatch(line)) {
      final found = _readTags(line);
      if (found.isNotEmpty) {
        // A tag after moves is the first of the next game. So is one that this game has already, in a file
        // with games that have no moves at all.
        if (hasMoves || (found.containsKey('Event') && tags.containsKey('Event'))) yield take();
        tags.addAll(found);
        continue;
      }
    }
    // Meant for another program.
    if (!isInComment && line.startsWith('%')) continue;

    isInComment = _isInCommentAfter(line, isInComment);
    if (line.trim().isNotEmpty) hasMoves = true;
    if (hasMoves) moves.write(line);
  }
  if (hasMoves || tags.isNotEmpty) yield take();
}

Map<String, String> _readTags(String line) {
  final all = _tag.allMatches(line).toList();
  // Several on a line, or one as it should be.
  final isRight = line.replaceAll(_tag, '').trim().isEmpty;
  if (isRight && all.isNotEmpty) {
    return {
      for (final tag in all)
        tag[1]!: tag[2]!.replaceAllMapped(RegExp(r'\\(["\\])'), (it) => it[1]!).trim(),
    };
  }
  // One with quotation marks or backslashes in it.
  final tag = _tagLine.firstMatch(line);
  return tag == null ? const {} : {tag[1]!: tag[2]!.trim()};
}

String _writeTags(Map<String, String> tags) => [
  for (final MapEntry(:key, :value) in tags.entries)
    '[$key "${value.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"]\n',
].join();

final _commentStart = RegExp('[{;]');

bool _isInCommentAfter(String line, bool isInComment) {
  for (var i = 0; i < line.length; i++) {
    final next = isInComment ? line.indexOf('}', i) : line.indexOf(_commentStart, i);
    if (next < 0) break;
    // The rest of the line is a comment.
    if (line[next] == ';') break;
    isInComment = !isInComment;
    i = next;
  }
  return isInComment;
}
