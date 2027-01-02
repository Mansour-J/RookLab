import 'dart:typed_data';

import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/epub/chess_font.dart';
import 'package:rooklab/documents/epub/epub_file.dart';
import 'package:rooklab/documents/epub/epub_package.dart';
import 'package:rooklab/documents/epub/style_sheet.dart';
import 'package:rooklab/documents/epub/xhtml_blocks.dart';
import 'package:rooklab/documents/picture_size.dart';
import 'package:rooklab/documents/text_document.dart';
import 'package:rooklab/documents/time_limit.dart';
import 'package:rooklab/scanner/picture.dart';

/// Opens an ePub. Throws a [DocumentException] if that does not work.
Future<TextDocument> openEpub(String path) async {
  final text = await runWithin(const Duration(minutes: 1), () => _read(path));
  return _EpubDocument(EpubFile.open(path), text);
}

typedef _EpubText = ({
  String? title,
  List<List<Block>> pages,
  List<Chapter> chapters,

  /// The pages of everything to which a link leads.
  Map<String, int> targets,
  String? cover,
});

final class _EpubDocument implements TextDocument {
  _EpubDocument(this._file, this._text);

  /// For the pictures, which are read when they are needed.
  final EpubFile _file;
  final _EpubText _text;
  bool _isClosed = false;

  @override
  String? get title => _text.title;

  @override
  int get length => _text.pages.length;

  @override
  List<Chapter> get chapters => _text.chapters;

  @override
  String? get cover => _text.cover;

  @override
  List<Block> blocksOf(int page) => _text.pages[page - 1];

  @override
  Uint8List? pictureFile(String name) {
    final file = _isClosed ? null : _file.read(name);
    return file == null || sizeOfPicture(file) == null ? null : file;
  }

  @override
  int? pageOfLink(String target) => _text.targets[target] ?? _text.targets[target.split('#').first];

  @override
  Stream<Picture?> picturesOf(int page) async* {
    for (final figure in blocksOf(page).figures) {
      final file = figure is PictureBlock ? pictureFile(figure.name) : null;
      yield file == null ? null : await Picture.read(file);
    }
  }

  @override
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    _file.close();
  }
}

// What follows runs in another isolate.

/// About how many letters there are on a page. Whoever changes this, or anything else about where a page ends, moves the
/// notes and the diagrams in the books that people have.
const _pageLength = 1800;

/// How many letters would need as much room as a picture, and as the space between two paragraphs.
const _pictureLength = 500;
const _gapLength = 40;

/// Letters are larger than the pictures of pieces that some books have between the moves.
const _smallPicture = 48;

_EpubText _read(String path) {
  final file = EpubFile.open(path);
  try {
    final package = readPackage(file);
    final styles = StyleSheet();
    for (final name in package.styles.take(50)) {
      styles.add(file.readText(name) ?? '');
    }
    final small = <String, bool>{};
    bool isSmall(String name) => small[name] ??= switch (file.read(name)) {
      final picture? => (sizeOfPicture(picture)?.height ?? _smallPicture) < _smallPicture,
      null => false,
    };

    final pages = <List<Block>>[];
    final anchors = <String, int>{};
    for (final name in package.chapters) {
      final source = file.readText(name);
      if (source == null) continue;
      final chapter = readChapter(source, name: name, styles: styles, isSmall: isSmall);
      final moved = <int, int>{};
      final blocks = withBoards(chapter.blocks, onMoved: (from, to) => moved[from] = to);
      anchors[name] = pages.length + 1;
      if (blocks.isEmpty) continue;
      final pageOf = _paginate(blocks, pages);
      for (final MapEntry(key: id, value: block) in chapter.anchors.entries) {
        anchors['$name#$id'] = pageOf[moved[block] ?? blocks.length - 1];
      }
    }
    if (pages.isEmpty) throw const DocumentException(DocumentProblem.damaged);
    final length = pages.length;
    int? find(String target) => switch (anchors[target] ?? anchors[target.split('#').first]) {
      final page? => page.clamp(1, length),
      null => null,
    };
    return (
      title: package.title,
      pages: pages,
      chapters: [
        for (final (:title, :target, :depth) in package.contents)
          if (find(target) case final page?) (title: title, page: page, depth: depth),
      ],
      targets: {for (final link in pages.expand((it) => it).expand(_linksOf)) link: ?find(link)},
      cover: package.cover,
    );
  } finally {
    file.close();
  }
}

/// Adds the [blocks] of a chapter to the [pages], and returns the page of each of them.
List<int> _paginate(List<Block> blocks, List<List<Block>> pages) {
  final pageOf = <int>[];
  var page = <Block>[];
  var length = 0;
  for (final block in blocks) {
    final isHeading = block is Paragraph && block.heading > 0;
    // A heading at the end of a page would be far from its text.
    if (page.isNotEmpty && length > (isHeading ? _pageLength * 0.7 : _pageLength)) {
      pages.add(page);
      page = [];
      length = 0;
    }
    page.add(block);
    pageOf.add(pages.length + 1);
    length += switch (block) {
      Paragraph(:final text) => text.length + _gapLength,
      TableBlock(:final rows) => [
        for (final row in rows)
          for (final cell in row) ...cell,
      ].fold(rows.length * _gapLength, (sum, words) => sum + words.text.length),
      PictureBlock() || BoardBlock() => _pictureLength,
      RuleBlock() => _gapLength,
    };
  }
  pages.add(page);
  return pageOf;
}

Iterable<String> _linksOf(Block block) => [
  for (final part in switch (block) {
    Paragraph(:final words) => words,
    TableBlock(:final rows) => rows.expand((row) => row.expand((cell) => cell)),
    _ => const <Words>[],
  })
    ?part.link,
];
