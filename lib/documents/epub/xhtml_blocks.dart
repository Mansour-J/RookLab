import 'dart:math' as math;

import 'package:html/dom.dart';
import 'package:html/parser.dart' as html;
import 'package:rooklab/documents/epub/epub_file.dart';
import 'package:rooklab/documents/epub/style_sheet.dart';
import 'package:rooklab/documents/text_document.dart';

/// Reads a file in XML, or a web page that should be XML. Errors in it do not matter, as in a browser.
Document parseMarkup(String source) => html.parse(
  source
      .replaceFirst(RegExp(r'^\s*<\?xml[^>]*>'), '')
      // In HTML, such an element has no end, and all that follows would be in it.
      .replaceAllMapped(
        _closedAtOnce,
        (tag) => _withoutEnd.contains(tag[1]!.toLowerCase())
            ? tag[0]!
            : '<${tag[1]}${tag[2]}></${tag[1]}>',
      ),
);

final _closedAtOnce = RegExp('<([a-zA-Z][\\w:.-]*)((?:\\s(?:[^<>"\']|"[^"<]*"|\'[^\'<]*\')*)?)/>');

const _withoutEnd = {'br', 'hr', 'img', 'image', 'col', 'wbr', 'input', 'link', 'meta', 'source'};

/// A chapter as blocks, and which block each anchor in it belongs to.
typedef ChapterText = ({List<Block> blocks, Map<String, int> anchors});

/// Turns a chapter into blocks. Nothing in it can do anything: scripts are left out, and nothing comes from the internet.
ChapterText readChapter(
  String source, {
  required String name,
  required StyleSheet styles,

  /// Whether a picture is no larger than a few letters, and belongs between them.
  required bool Function(String name) isSmall,
}) {
  final reader = _ChapterReader(name, styles, isSmall);
  if (parseMarkup(source).body case final body?) reader.read(body);
  return (blocks: reader.blocks, anchors: reader.anchors);
}

const _leftOut = {
  'script', 'style', 'head', 'title', 'template', 'iframe', 'object', 'embed', 'audio', 'video', //
  'canvas', 'button', 'input', 'select', 'textarea', 'rp', 'rt', 'metadata', 'defs',
};

const _onLinesOfTheirOwn = {
  'address',
  'article',
  'aside',
  'blockquote',
  'body',
  'caption',
  'center',
  'dd',
  'details',
  'div',
  'dl', //
  'dt',
  'fieldset',
  'figcaption',
  'figure',
  'footer',
  'form',
  'h1',
  'h2',
  'h3',
  'h4',
  'h5',
  'h6',
  'header', //
  'legend',
  'li',
  'main',
  'nav',
  'ol',
  'p',
  'pre',
  'section',
  'summary',
  'table',
  'td',
  'th',
  'tr',
  'ul',
};

/// What a paragraph has from the elements around it.
typedef _Surroundings = ({int heading, int indent, bool isCentred, bool isFixed, String? link});

const _indented = {'ul', 'ol', 'blockquote', 'dd'};

final class _ChapterReader {
  _ChapterReader(this._name, this._styles, this._isSmall);

  final String _name;
  final StyleSheet _styles;
  final bool Function(String name) _isSmall;

  final blocks = <Block>[];
  final anchors = <String, int>{};

  /// The paragraph that is being read.
  final _words = <Words>[];
  int _length = 0;
  _Surroundings _in = (heading: 0, indent: 0, isCentred: false, isFixed: false, link: null);
  String? _marker;
  int _depth = 0;

  /// Nobody writes books like this, but some files are made to break readers.
  static const _maxDepth = 150;
  static const _maxBlocks = 100000;

  /// Longer paragraphs are cut, because a screen draws them as a whole.
  static const _maxLength = 4000;

  void read(Element element) => _readElement(element, plainLook);

  void _readElement(Element element, TextLook around) {
    final tag = (element.localName ?? '').split(':').last;
    if (_leftOut.contains(tag) || _depth > _maxDepth || blocks.length > _maxBlocks) return;
    var look = _styles.lookOf(tag, element.classes, element.attributes['style'], parent: around);
    look = switch (tag) {
      'b' || 'strong' || 'th' || 'dt' => look.but(isBold: true),
      'i' || 'em' || 'cite' || 'var' || 'dfn' => look.but(isItalic: true),
      'sup' => look.but(isRaised: true),
      'center' => look.but(isCentred: true),
      'pre' => look.but(isFixed: true),
      _ => look,
    };
    if (look.isHidden || element.attributes.containsKey('hidden')) return;
    if (element.id.isNotEmpty) anchors[element.id] = blocks.length;
    if (element.attributes['name'] case final name? when tag == 'a') {
      anchors[name] = blocks.length;
    }
    _depth++;
    final isBlock = _onLinesOfTheirOwn.contains(tag);
    if (isBlock) _endParagraph();
    final before = _in;
    _in = (
      heading: isBlock ? _headingOf(tag, element, look) : before.heading,
      indent: before.indent + (_indented.contains(tag) ? 1 : 0),
      isCentred: isBlock ? look.isCentred : before.isCentred,
      isFixed: isBlock ? look.isFixed : before.isFixed,
      link: switch (element.attributes['href']) {
        final target? when tag == 'a' && target.isNotEmpty => followLink(target, from: _name),
        _ => before.link,
      },
    );
    switch (tag) {
      case 'br':
        if (_words.isNotEmpty) _addText('\n', look.but(isFixed: true));
      case 'hr':
        _endParagraph();
        blocks.add(const RuleBlock());
      case 'img' || 'image':
        _addPicture(element, look);
      case 'table':
        _readTable(element, look);
      case 'ul' || 'ol':
        _readList(element, look, isNumbered: tag == 'ol');
      default:
        _readChildren(element, look);
    }
    if (isBlock) _endParagraph();
    _in = before;
    _depth--;
  }

  int _headingOf(String tag, Element element, TextLook look) {
    if (tag.length == 2 && tag[0] == 'h') return int.parse(tag[1]);
    if (_in.heading > 0) return _in.heading;
    // Some books only say that a line is large. A whole chapter in large letters is no heading.
    if (look.size < 1.25 || element.text.length > 150) return 0;
    return look.size < 1.6 ? 3 : 2;
  }

  void _readChildren(Element element, TextLook look) {
    for (final node in element.nodes) {
      switch (node) {
        case Element():
          _readElement(node, look);
        case Text(:final data):
          _addText(data, look);
      }
    }
  }

  void _readList(Element element, TextLook look, {required bool isNumbered}) {
    var number = int.tryParse(element.attributes['start'] ?? '') ?? 1;
    for (final child in element.children) {
      if (child.localName == 'li') _marker = isNumbered ? '${number++}.' : '•';
      _readElement(child, look);
      _marker = null;
    }
  }

  /// Keeps a table if there are only words in it. Otherwise it is there to put pictures beside each other, and they come
  /// one after the other.
  void _readTable(Element table, TextLook look) {
    const maxColumns = 8;
    final start = blocks.length;
    final rows = <List<List<Words>>>[];
    var isSimple = true;
    for (final row in table.getElementsByTagName('tr')) {
      final cells = <List<Words>>[];
      for (final cell in row.children) {
        final first = blocks.length;
        _readElement(cell, look);
        final added = blocks.sublist(first);
        isSimple = isSimple && added.length < 2 && added.every((it) => it is Paragraph);
        cells.add([for (final block in added.whereType<Paragraph>()) ...block.words]);
      }
      isSimple = isSimple && cells.length <= maxColumns;
      if (cells.any((it) => it.isNotEmpty)) rows.add(cells);
    }
    final hasColumns = rows.any((row) => row.length > 1);
    if (!isSimple || !hasColumns || rows.length > 200) return;
    blocks
      ..removeRange(start, blocks.length)
      ..add(TableBlock(rows));
    anchors.updateAll((_, index) => math.min(index, start));
  }

  void _addText(String text, TextLook look) {
    var rest = look.isFixed ? text.replaceAll('\r', '') : text.replaceAll(_spaces, ' ');
    final isAtStart = _words.isEmpty || _words.last.text.contains(_spaceAtEnd);
    if (!look.isFixed && isAtStart && rest.startsWith(' ')) rest = rest.substring(1);
    while (rest.isNotEmpty) {
      final room = _maxLength - _length;
      var end = rest.length;
      if (end > room) {
        // Between two words if there are any.
        final space = rest.lastIndexOf(_spaces, math.max(0, room));
        end = space > 0 ? space + 1 : math.max(1, room);
      }
      _add(rest.substring(0, end), look);
      rest = rest.substring(end);
      if (rest.isNotEmpty) _endParagraph();
    }
  }

  // Not the space that keeps two words together.
  static final _spaces = RegExp(r'[ \t\r\n\f]+');
  static final _spaceAtEnd = RegExp(r'[ \t\n]$');

  void _add(String text, TextLook look, {String? picture}) {
    _length += text.length;
    final words = (
      text: text,
      isBold: look.isBold,
      isItalic: look.isItalic,
      isRaised: look.isRaised,
      link: _in.link,
      picture: picture,
    );
    if (_words.lastOrNull case final last? when last.looksLike(words)) {
      _words.last = (
        text: last.text + text,
        isBold: last.isBold,
        isItalic: last.isItalic,
        isRaised: last.isRaised,
        link: last.link,
        picture: null,
      );
    } else {
      _words.add(words);
    }
  }

  void _addPicture(Element element, TextLook look) {
    // In a drawing, it has another name.
    final source =
        element.attributes['src'] ??
        element.attributes.entries
            .where((it) => '${it.key}'.endsWith('href'))
            .map((it) => it.value)
            .firstOrNull;
    if (source == null || source.isEmpty) return;
    final name = followLink(source, from: _name);
    if (name == null) return;
    final description = element.attributes['alt']?.trim();
    if (_isSmall(name)) return _add(description ?? '', look, picture: name);
    // What was written before it stays before it.
    _endParagraph();
    blocks.add(PictureBlock(name, description: description?.isEmpty ?? true ? null : description));
  }

  void _endParagraph() {
    // An end of the line at the end says nothing, and neither do spaces.
    while (_words.isNotEmpty && _words.last.picture == null) {
      final last = _words.removeLast();
      final text = last.text.trimEndOfBlock();
      if (text.isEmpty) continue;
      _words.add((
        text: text,
        isBold: last.isBold,
        isItalic: last.isItalic,
        isRaised: last.isRaised,
        link: last.link,
        picture: null,
      ));
      break;
    }
    if (_words.isNotEmpty) {
      blocks.add(
        Paragraph(
          List.of(_words),
          heading: _in.heading,
          indent: math.min(_in.indent, 6),
          marker: _marker,
          isCentred: _in.isCentred,
          hasFixedWidth: _in.isFixed,
        ),
      );
      _marker = null;
    }
    _words.clear();
    _length = 0;
  }
}

extension on String {
  String trimEndOfBlock() => replaceFirst(RegExp(r'[ \t\r\n]+$'), '');
}

extension on Words {
  bool looksLike(Words other) =>
      picture == null &&
      other.picture == null &&
      isBold == other.isBold &&
      isItalic == other.isItalic &&
      isRaised == other.isRaised &&
      link == other.link;
}

extension on TextLook {
  TextLook but({bool? isBold, bool? isItalic, bool? isRaised, bool? isCentred, bool? isFixed}) => (
    isBold: isBold ?? this.isBold,
    isItalic: isItalic ?? this.isItalic,
    isRaised: isRaised ?? this.isRaised,
    isCentred: isCentred ?? this.isCentred,
    isFixed: isFixed ?? this.isFixed,
    isHidden: isHidden,
    size: size,
  );
}
