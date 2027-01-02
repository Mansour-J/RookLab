import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:rooklab/documents/djvu/bzz.dart';
import 'package:rooklab/documents/document.dart';

const _damaged = DocumentException(
  DocumentProblem.damaged,
  'The parts of the file are not where they should be',
);

/// Where something is in the file. [start] is the first byte after its name and its length.
typedef DjvuChunk = ({String name, int start, int length});

/// The parts of a DjVu file, as chapter 8 of the specification has them: pages, and what several of them share. They
/// stay in the file until somebody wants them.
final class DjvuFile {
  DjvuFile._(this._file, this._length);

  /// Throws a [DocumentException] if it has no pages that can be read.
  factory DjvuFile.open(String path) {
    final RandomAccessFile opened;
    try {
      opened = File(path).openSync();
    } on FileSystemException {
      throw const DocumentException(DocumentProblem.missing);
    }
    final file = DjvuFile._(opened, opened.lengthSync());
    try {
      file._readParts();
      if (file.pages.isEmpty) throw _damaged;
      return file;
    } on Object {
      file.close();
      rethrow;
    }
  }

  final RandomAccessFile _file;
  final int _length;

  /// Where each page begins.
  final pages = <int>[];

  /// Where each part begins, by the name that others use for it.
  final _places = <String, int>{};

  /// The number of each page by its name.
  final _numbers = <String, int>{};

  /// The contents of the book, if it has any.
  Uint8List? outline;

  // More than any book has. Some files are made to keep a reader busy for ever.
  static const _maxPages = 20000;
  static const _maxChunks = 4000;
  static const _maxChunkLength = 64 * 1024 * 1024;

  void close() => _file.closeSync();

  Uint8List _read(int start, int length) {
    if (start < 0 || length < 0 || start + length > _length) throw _damaged;
    try {
      _file.setPositionSync(start);
      final data = _file.readSync(length);
      if (data.length < length) throw _damaged;
      return data;
    } on FileSystemException {
      throw _damaged;
    }
  }

  Uint8List read(DjvuChunk chunk) {
    if (chunk.length > _maxChunkLength) throw _damaged;
    return _read(chunk.start, chunk.length);
  }

  DjvuChunk _chunkAt(int place) {
    final head = _read(place, 8);
    return (
      name: ascii.decode(Uint8List.sublistView(head, 0, 4), allowInvalid: true),
      start: place + 8,
      length: ByteData.sublistView(head).getUint32(4),
    );
  }

  /// What is in the part at this [place], which has to be of a certain [kind]: all of it, or the first ones.
  List<DjvuChunk> chunksOf(int place, {required String kind, int most = _maxChunks}) {
    final whole = _chunkAt(place);
    if (whole.name != 'FORM' || _kindOf(whole) != kind) throw _damaged;
    final chunks = <DjvuChunk>[];
    // If the end of the file is missing, what is there can still be used.
    final end = math.min(whole.start + whole.length, _length);
    for (var at = whole.start + 4; at + 8 <= end && chunks.length < most;) {
      final chunk = _chunkAt(at);
      chunks.add(chunk);
      at = chunk.start + chunk.length + (chunk.length & 1);
    }
    return chunks;
  }

  String _kindOf(DjvuChunk form) => ascii.decode(_read(form.start, 4), allowInvalid: true);

  /// Where the part with this name begins, for what is shared.
  int? placeOf(String name) => _places[name];

  /// The number of the page that a link leads to, or null if it leads to something else.
  int? pageOf(String link) {
    if (!link.startsWith('#')) return null;
    final name = link.substring(1);
    if (_numbers[name] case final page?) return page;
    final number = int.tryParse(name);
    return number != null && number >= 1 && number <= pages.length ? number : null;
  }

  void _readParts() {
    // Before the first part, there are four letters that belong to no part.
    const first = 4;
    final whole = _chunkAt(first);
    if (whole.name != 'FORM') throw _damaged;
    switch (_kindOf(whole)) {
      case 'DJVU':
        pages.add(first);
      case 'DJVM':
        final chunks = chunksOf(first, kind: 'DJVM');
        if (chunks.isEmpty || chunks.first.name != 'DIRM') throw _damaged;
        _readDirectory(read(chunks.first));
        if (chunks.length > 1 && chunks[1].name == 'NAVM') outline = read(chunks[1]);
      default:
        throw _damaged;
    }
  }

  void _readDirectory(Uint8List data) {
    // Without this, the pages are in files of their own, and this one has nothing but their names.
    if (data.length < 3 || data[0] & 0x80 == 0) throw _damaged;
    final count = data[1] << 8 | data[2];
    final end = 3 + count * 4;
    if (data.length < end) throw _damaged;
    final offsets = ByteData.sublistView(data, 3, end);
    final facts = unpackBzz(Uint8List.sublistView(data, end));
    // The length of each part, which it says itself as well, one byte about what it is, and its names.
    var at = count * 4;
    String nextText() {
      final start = at;
      while (at < facts.length && facts[at] != 0) {
        at++;
      }
      return utf8.decode(Uint8List.sublistView(facts, start, at++), allowMalformed: true);
    }

    for (var i = 0; i < count && at < facts.length; i++) {
      final place = offsets.getUint32(i * 4);
      final flags = facts[count * 3 + i];
      final id = nextText();
      final others = [if (flags & 0x80 != 0) nextText(), if (flags & 0x40 != 0) nextText()];
      _places.putIfAbsent(id, () => place);
      if (flags & 0x3F != 1 || pages.length == _maxPages) continue;
      pages.add(place);
      for (final name in [id, ...others]) {
        _numbers.putIfAbsent(name, () => pages.length);
      }
    }
  }
}
