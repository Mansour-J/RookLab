import 'dart:convert';
import 'dart:typed_data';

import 'package:rooklab/statistics/error_report.dart';

/// What Android has written down about a crash in code that is not in Dart or Kotlin, such as Stockfish or Flutter
/// itself: the signal that ended the app, and where that was. Null if it cannot be read.
///
/// The format is in https://android.googlesource.com/platform/system/core/+/refs/heads/main/debuggerd/proto/tombstone.proto.
/// There is much more in it, such as what was in the memory. Nothing of that is read.
({String? signal, String? code, List<Frame> frames})? readTombstone(Uint8List bytes) {
  try {
    final tombstone = _Message(bytes);
    final thread = tombstone.number(6);
    final signal = tombstone.message(10);
    return (
      signal: signal?.text(2),
      code: signal?.text(4),
      frames: [
        for (final entry in tombstone.messages(16))
          if (entry.number(1) == thread)
            for (final frame in entry.message(2)?.messages(4) ?? const <_Message>[])
              nativeFrame(
                function: frame.text(4),
                path: frame.text(6) ?? '',
                offset: frame.number(1) ?? 0,
              ),
      ],
    );
  } on FormatException {
    return null;
  }
}

/// A place in a library. Those that are not ours have no names of functions, and then the [offset] says where it is.
Frame nativeFrame({String? function, required String path, required int offset}) {
  final library = Frame.baseName(path);
  return Frame(
    language: 'native',
    function: function == null || function.isEmpty
        ? '$library+0x${offset.toRadixString(16)}'
        // The same function has another number in each version of Android.
        : function.replaceFirst(RegExp(r'\(?\.__uniq\.\d+\)?'), '').trim(),
    file: library,
    // The libraries of Android are somewhere else.
    isOurs: path.contains('app.rooklab'),
  );
}

/// Where the app was when it did not answer, from the text that Android writes then. That has every thread in it, and
/// the app answers in the one that is called `main`.
List<Frame> readMainThread(String trace) {
  final lines = trace.split('\n');
  final start = lines.indexWhere((line) => line.startsWith('"main"'));
  if (start < 0) return const [];
  return [
    for (final line in lines.skip(start + 1).takeWhile((line) => line.trim().isNotEmpty))
      if (_nativeLine.firstMatch(line) case final match?)
        nativeFrame(
          function: _nativeName.firstMatch(match[3]!)?[1],
          path: match[2]!,
          offset: int.parse(match[1]!, radix: 16),
        )
      else if (_javaLine.firstMatch(line) case final match?)
        javaFrame(match[1]!, file: match[2], line: int.tryParse(match[3] ?? '')),
  ];
}

/// Such as `native: #01 pc 0000000000123456  /data/app/…/base.apk!libflutter.so (offset 0x1000) (Name+12) (BuildId: …)`.
final _nativeLine = RegExp(r'^\s*native: #\d+ pc ([0-9a-f]+)\s+(\S+)(.*)$');
final _nativeName = RegExp(r'\((?!offset )(.+)\+\d+\)');

/// Such as `at android.os.Looper.loop(Looper.java:313)`.
final _javaLine = RegExp(r'^\s*at ([\w.$<>]+)\(([^:)]*)(?::(\d+))?\)');

/// A place in Kotlin or Java. The [function] has its class before it.
Frame javaFrame(String function, {String? file, int? line}) => Frame(
  language: 'kotlin',
  function: function,
  file: file,
  line: line,
  isOurs: function.startsWith('app.rooklab.'),
);

/// A message in the format of Protocol Buffers, of which only the fields are read that somebody asks for.
class _Message {
  _Message(this._bytes) {
    var at = 0;
    (int, int) readNumber() {
      var value = 0;
      for (var shift = 0; shift < 70; shift += 7) {
        if (at >= _bytes.length) break;
        final byte = _bytes[at++];
        if (shift < 64) value |= (byte & 0x7f) << shift;
        if (byte < 0x80) return (value, at);
      }
      throw const FormatException('A number has no end');
    }

    while (at < _bytes.length) {
      final (tag, _) = readNumber();
      final field = tag >> 3;
      switch (tag & 7) {
        case 0:
          _numbers[field] = readNumber().$1;
        case 1:
          at += 8;
        case 2:
          final (length, start) = readNumber();
          if (length < 0 || start + length > _bytes.length) {
            throw const FormatException('A field is too long');
          }
          (_parts[field] ??= []).add(Uint8List.sublistView(_bytes, start, at = start + length));
        case 5:
          at += 4;
        default:
          throw const FormatException('There is no such kind of field');
      }
    }
  }

  final Uint8List _bytes;
  final _numbers = <int, int>{};
  final _parts = <int, List<Uint8List>>{};

  int? number(int field) => _numbers[field];

  String? text(int field) => switch (_parts[field]) {
    [..., final last] => utf8.decode(last, allowMalformed: true),
    _ => null,
  };

  _Message? message(int field) => messages(field).lastOrNull;

  Iterable<_Message> messages(int field) => (_parts[field] ?? const []).map(_Message.new);
}
