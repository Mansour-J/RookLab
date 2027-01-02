import 'package:html/dom.dart' as dom;
import 'package:html/dom.dart' show Element;
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/epub/epub_file.dart';
import 'package:rooklab/documents/epub/xhtml_blocks.dart';

/// What an ePub says about itself.
typedef EpubPackage = ({
  String? title,

  /// The chapters, in the order in which one reads them.
  List<String> chapters,
  List<String> styles,

  /// The picture on the front.
  String? cover,
  List<EpubEntry> contents,
});

/// An entry in the contents, with the place where it leads.
typedef EpubEntry = ({String title, String target, int depth});

const _maxEntries = 5000;
const _maxDepth = 8;

/// Throws a [DocumentException] if it is no book, or a locked one.
EpubPackage readPackage(EpubFile file) {
  const damaged = DocumentException(DocumentProblem.damaged);
  final container = file.readText('META-INF/container.xml');
  final name = container == null
      ? null
      : parseMarkup(container)
            .getElementsByTagName('rootfile')
            .firstOrNull
            ?.attributes['full-path'];
  final source = name == null ? null : file.readText(name);
  if (name == null || source == null) throw damaged;
  final package = parseMarkup(source);

  final files = <String, ({String name, String type, List<String> properties})>{};
  for (final item in package._named('item')) {
    final path = followLink(item.attributes['href'] ?? '', from: name);
    if (path == null) continue;
    files[item.attributes['id'] ?? ''] = (
      name: path,
      type: item.attributes['media-type'] ?? '',
      properties: (item.attributes['properties'] ?? '').split(' '),
    );
  }
  final chapters = <String>{
    for (final item in package._named('itemref'))
      if (files[item.attributes['idref']] case (:final name, type: _, properties: _)?
          when file.has(name))
        name,
  };
  if (chapters.isEmpty) throw damaged;
  if (_isLocked(file, chapters)) throw const DocumentException(DocumentProblem.isLocked);

  final coverId = package
      ._named('meta')
      .where((it) => it.attributes['name'] == 'cover')
      .firstOrNull
      ?.attributes['content'];
  final contents = files.values.where((it) => it.properties.contains('nav')).firstOrNull;
  final older = files.values.where((it) => it.type == 'application/x-dtbncx+xml').firstOrNull;
  final entries = [if (contents != null) ..._readContents(file, contents.name)];
  return (
    title: package._named('title').firstOrNull?.text.trim(),
    chapters: chapters.toList(),
    styles: [
      for (final item in files.values)
        if (item.type == 'text/css') item.name,
    ],
    cover: files.values
        .where((it) => it.properties.contains('cover-image'))
        .followedBy([?files[coverId]])
        .map((it) => it.name)
        .where(file.has)
        .firstOrNull,
    contents: entries.isEmpty && older != null ? _readOlderContents(file, older.name) : entries,
  );
}

/// Whether the chapters are encrypted. Fonts often are in some way, and that does not matter here.
bool _isLocked(EpubFile file, Set<String> chapters) {
  final source = file.readText('META-INF/encryption.xml');
  if (source == null) return false;
  final names = {for (final chapter in chapters) chapter.toLowerCase()};
  return parseMarkup(source)
      ._named('cipherreference')
      .map((it) => followLink(it.attributes['uri'] ?? '', from: ''))
      .any((it) => names.contains(it?.toLowerCase()));
}

/// The contents of an ePub 3: a list in a web page.
List<EpubEntry> _readContents(EpubFile file, String name) {
  final source = file.readText(name);
  if (source == null) return const [];
  final navs = parseMarkup(source).getElementsByTagName('nav');
  final nav = navs.where((it) => it.attributes['epub:type']?.split(' ').contains('toc') ?? false);
  final entries = <EpubEntry>[];
  void read(Element list, int depth) {
    for (final item in list.children) {
      if (entries.length >= _maxEntries) return;
      for (final child in item.children) {
        switch (child.localName) {
          case 'a':
            _addEntry(entries, child.text, child.attributes['href'], from: name, depth: depth);
          case 'ol' when depth < _maxDepth:
            read(child, depth + 1);
        }
      }
    }
  }

  for (final list in (nav.firstOrNull ?? navs.firstOrNull)?.children ?? const <Element>[]) {
    if (list.localName == 'ol') read(list, 0);
  }
  return entries;
}

/// The contents of an ePub 2, a file of its own kind.
List<EpubEntry> _readOlderContents(EpubFile file, String name) {
  final source = file.readText(name);
  if (source == null) return const [];
  final entries = <EpubEntry>[];
  void read(Element parent, int depth) {
    for (final point in parent.children.where((it) => it.localName == 'navpoint')) {
      if (entries.length >= _maxEntries) return;
      Element? child(String name) => point.children.where((it) => it.localName == name).firstOrNull;
      _addEntry(
        entries,
        child('navlabel')?.text ?? '',
        child('content')?.attributes['src'],
        from: name,
        depth: depth,
      );
      if (depth < _maxDepth) read(point, depth + 1);
    }
  }

  if (parseMarkup(source)._named('navmap').firstOrNull case final map?) read(map, 0);
  return entries;
}

void _addEntry(
  List<EpubEntry> entries,
  String title,
  String? link, {
  required String from,
  required int depth,
}) {
  final text = title.replaceAll(RegExp(r'\s+'), ' ').trim();
  final target = link == null ? null : followLink(link, from: from);
  if (text.isNotEmpty && target != null) entries.add((title: text, target: target, depth: depth));
}

extension on dom.Document {
  /// The elements with this [name] in small letters, whatever stands before its colon.
  Iterable<Element> _named(String name) => getElementsByTagName('*').where((element) {
    final tag = element.localName ?? '';
    return tag == name || tag.endsWith(':$name');
  });
}
