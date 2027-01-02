import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:rooklab/documents/djvu/bzz.dart';
import 'package:rooklab/documents/djvu/djvu_file.dart';
import 'package:rooklab/documents/djvu/djvu_page.dart';
import 'package:rooklab/documents/djvu/jb2.dart';
import 'package:rooklab/documents/djvu/wavelet_picture.dart';
import 'package:rooklab/documents/document.dart';

const _damaged = DocumentException(DocumentProblem.damaged, 'A page cannot be read');

/// Reads a DjVu file, the format of many scanned books. Written from its public specification. See ARCHITECTURE.md for
/// why, and for what is not supported.
final class DjvuPages implements PageSource {
  DjvuPages._(this._file);

  factory DjvuPages.open(String path) => DjvuPages._(DjvuFile.open(path));

  final DjvuFile _file;

  static const _maxChapters = 5000;
  static const _maxDepth = 8;
  static const _maxText = 100000;

  /// Parts that several pages share can share others themselves, but not in a circle.
  static const _maxShared = 20;

  /// One is what a page has. Each more could keep a reader busy for a while.
  static const _maxOfAKind = 3;

  @override
  void close() => _file.close();

  @override
  late final List<Size> sizes = [
    for (final place in _file.pages)
      switch (_infoAt(place)) {
        final info? when info.quarterTurns.isOdd => soundSize(
          _points(info.height, info),
          _points(info.width, info),
        ),
        final info? => soundSize(_points(info.width, info), _points(info.height, info)),
        null => soundSize(0, 0),
      },
  ];

  static double _points(int dots, DjvuInfo info) => dots * 72 / info.dotsPerInch;

  /// A page that is damaged is no reason not to show the others.
  DjvuInfo? _infoAt(int place) {
    try {
      return _readInfo(_file.chunksOf(place, kind: 'DJVU', most: 1));
    } on DocumentException {
      return null;
    }
  }

  DjvuInfo _readInfo(List<DjvuChunk> chunks) {
    if (chunks.isEmpty || chunks.first.name != 'INFO') throw _damaged;
    return DjvuInfo(_file.read(chunks.first));
  }

  /// The chunks of a page and of what it shares with others, in the order in which they count.
  Iterable<DjvuChunk> _chunksOf(int page) sync* {
    final seen = <int>{};
    Iterable<DjvuChunk> read(int place, String kind) sync* {
      if (seen.length == _maxShared || !seen.add(place)) throw _damaged;
      for (final chunk in _file.chunksOf(place, kind: kind)) {
        if (chunk.name == 'INCL') {
          final shared = _file.placeOf(utf8.decode(_file.read(chunk), allowMalformed: true).trim());
          if (shared == null) throw _damaged;
          yield* read(shared, 'DJVI');
        } else {
          yield chunk;
        }
      }
    }

    yield* read(_file.pages[page - 1], 'DJVU');
  }

  /// The pages that were drawn last. The parts of one page mostly follow one another.
  final _drawn = <int, DjvuPage>{};
  static const _maxDrawn = 2;

  /// The shapes that the last pages shared, by where they are in the file.
  final _dictionaries = <int, List<Shape>>{};
  static const _maxDictionaries = 2;

  @override
  Uint8List draw(int page, {required int width, required int height, required PagePart part}) {
    final ready = _drawn.remove(page) ?? _readPage(page);
    while (_drawn.length >= _maxDrawn) {
      _drawn.remove(_drawn.keys.first);
    }
    _drawn[page] = ready;
    return ready.draw(width: width, height: height, part: part);
  }

  DjvuPage _readPage(int page) {
    DjvuInfo? info;
    WaveletPicture? background, foreground;
    Jb2Image? mask;
    DjvuPalette? palette;
    var dictionary = const <Shape>[];
    var dictionaries = 0;
    for (final chunk in _chunksOf(page)) {
      if (info == null && chunk.name != 'INFO') throw _damaged;
      switch (chunk.name) {
        case 'INFO':
          info ??= DjvuInfo(_file.read(chunk));
        case 'Djbz':
          if (++dictionaries > _maxOfAKind) throw _damaged;
          dictionary = _readDictionary(chunk, dictionary);
        case 'Sjbz':
          mask ??= readJb2(_file.read(chunk), dictionary: dictionary);
        case 'FGbz':
          palette ??= DjvuPalette(_file.read(chunk));
        case 'FG44':
          foreground ??= WaveletPicture(_file.read(chunk));
        case 'BG44':
          final data = _file.read(chunk);
          if (background == null) {
            background = WaveletPicture(data);
          } else {
            background.add(data);
          }
        case 'Smmr' || 'BGjp' || 'FGjp':
          // Hardly any file has these. Half of a page would be worse than none.
          throw const DocumentException(
            DocumentProblem.damaged,
            'A kind of picture that is not supported',
          );
      }
    }
    if (info == null) throw _damaged;
    return DjvuPage(
      info,
      background: background,
      foreground: foreground,
      mask: mask,
      palette: palette,
    );
  }

  List<Shape> _readDictionary(DjvuChunk chunk, List<Shape> shared) {
    final ready =
        _dictionaries.remove(chunk.start) ??
        readJb2Dictionary(_file.read(chunk), dictionary: shared);
    while (_dictionaries.length >= _maxDictionaries) {
      _dictionaries.remove(_dictionaries.keys.first);
    }
    return _dictionaries[chunk.start] = ready;
  }

  /// What is in the chunks with one of two names. With the second one they are packed.
  Iterable<Uint8List> _textsOf(int page, String plain, String packed) =>
      _chunksOf(page)
          .where((chunk) => chunk.name == plain || chunk.name == packed)
          .take(_maxOfAKind)
          .map((chunk) => chunk.name == plain ? _file.read(chunk) : unpackBzz(_file.read(chunk)));

  @override
  String textOf(int page) {
    final text = _textsOf(page, 'TXTa', 'TXTz').firstOrNull;
    if (text == null || text.length < 3) return '';
    final length = text[0] << 16 | text[1] << 8 | text[2];
    final end = math.min<int>(3 + math.min(length, _maxText), text.length);
    // Where a column, a region or a paragraph ends, there is a sign for that.
    return utf8
        .decode(Uint8List.sublistView(text, 3, end), allowMalformed: true)
        .replaceAll(RegExp('[\x0B\x1D\x1F]'), '\n')
        .trim();
  }

  @override
  late final String? title = () {
    try {
      for (final text in _textsOf(1, 'ANTa', 'ANTz')) {
        final notes = utf8.decode(text, allowMalformed: true);
        final facts = notes.indexOf('(metadata');
        if (facts < 0) continue;
        // Searching a long text for something that begins again and again would take for ever.
        final end = math.min(facts + 4000, notes.length);
        final found = RegExp(
          r'\(title\s+"((?:[^"\\]|\\.)*)"',
          caseSensitive: false,
        ).firstMatch(notes.substring(facts, end));
        final title = found?[1]!.replaceAllMapped(RegExp(r'\\(.)'), (match) => match[1]!).trim();
        if (title != null && title.isNotEmpty) return title;
      }
      return null;
    } on DocumentException {
      return null;
    }
  }();

  @override
  late final List<Chapter> chapters = () {
    final packed = _file.outline;
    if (packed == null) return const <Chapter>[];
    try {
      return _readChapters(unpackBzz(packed));
    } on DocumentException {
      return const <Chapter>[];
    }
  }();

  List<Chapter> _readChapters(Uint8List data) {
    var at = 2;
    String? nextText() {
      if (at + 3 > data.length) return null;
      final length = data[at] << 16 | data[at + 1] << 8 | data[at + 2];
      at += 3;
      if (at + length > data.length) return null;
      return utf8.decode(Uint8List.sublistView(data, at, at += length), allowMalformed: true);
    }

    final found = <Chapter>[];
    // How many are still to come, for each that the next one is a part of.
    final left = <int>[];
    while (at < data.length && found.length < _maxChapters) {
      while (left.isNotEmpty && left.last == 0) {
        left.removeLast();
      }
      if (left.isNotEmpty) left.last--;
      final depth = left.length;
      final parts = data[at++];
      final title = nextText();
      final link = nextText();
      if (title == null || link == null) break;
      final page = _file.pageOf(link);
      final text = title.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (page != null && text.isNotEmpty) {
        found.add((
          title: text.substring(0, math.min(text.length, 300)),
          page: page,
          depth: math.min(depth, _maxDepth),
        ));
      }
      left.add(parts);
    }
    return found;
  }
}
