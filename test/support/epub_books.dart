import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

/// Writes an ePub. The [chapters] are web pages, or only what is in their body. The [files] are everything else, by their
/// names beside the chapters.
Uint8List makeEpub({
  String title = 'Small book',
  required Map<String, String> chapters,
  Map<String, Uint8List> files = const {},

  /// The contents as entries of a list, as in ePub 3.
  String? contents,

  /// The contents as in ePub 2.
  String? olderContents,
  String css = '',
  String? cover,

  /// Files beside the book, such as those that say how it is locked.
  Map<String, String> about = const {},
}) {
  String typeOf(String name) => switch (name.split('.').last) {
    'png' => 'image/png',
    'css' => 'text/css',
    _ => 'application/octet-stream',
  };
  final package =
      '''
<?xml version="1.0" encoding="UTF-8"?>
<package xmlns="http://www.idpf.org/2007/opf" version="3.0">
  <metadata xmlns:dc="http://purl.org/dc/elements/1.1/">
    <dc:title>$title</dc:title>
    ${cover == null ? '' : '<meta name="cover" content="$cover"/>'}
  </metadata>
  <manifest>
    <item id="style" href="style.css" media-type="text/css"/>
    ${contents == null ? '' : '<item id="nav" href="nav.xhtml" media-type="application/xhtml+xml" properties="scripted nav"/>'}
    ${olderContents == null ? '' : '<item id="ncx" href="toc.ncx" media-type="application/x-dtbncx+xml"/>'}
    ${[for (final name in files.keys) '<item id="$name" href="${Uri.encodeFull(name)}" media-type="${typeOf(name)}"/>'].join('\n')}
    ${[for (final name in chapters.keys) '<item id="$name" href="${Uri.encodeFull(name)}" media-type="application/xhtml+xml"/>'].join('\n')}
  </manifest>
  <spine>${[for (final name in chapters.keys) '<itemref idref="$name"/>'].join()}</spine>
</package>''';
  final archive = Archive();
  void add(String name, List<int> content) => archive.add(ArchiveFile.bytes(name, content));
  add('mimetype', utf8.encode('application/epub+zip'));
  add(
    'META-INF/container.xml',
    utf8.encode(
      '<container><rootfiles><rootfile full-path="OEBPS/book.opf"/></rootfiles></container>',
    ),
  );
  about.forEach((name, content) => add(name, utf8.encode(content)));
  add('OEBPS/book.opf', utf8.encode(package));
  add('OEBPS/style.css', utf8.encode(css));
  files.forEach((name, content) => add('OEBPS/$name', content));
  if (contents != null) {
    add(
      'OEBPS/nav.xhtml',
      utf8.encode(
        '<html><body><nav epub:type="toc"><h1>Contents</h1><ol>$contents</ol></nav></body></html>',
      ),
    );
  }
  if (olderContents != null) {
    add('OEBPS/toc.ncx', utf8.encode('<ncx><navMap>$olderContents</navMap></ncx>'));
  }
  chapters.forEach((name, content) {
    final page = content.startsWith('<')
        ? '<?xml version="1.0" encoding="utf-8"?>\n'
              '<html xmlns="http://www.w3.org/1999/xhtml"><head><title/></head><body>$content</body></html>'
        : content;
    add('OEBPS/$name', utf8.encode(page));
  });
  return ZipEncoder().encodeBytes(archive);
}

/// A white picture in a PNG file, or one with these [pixels]: red, green and blue of each.
Uint8List makePng(int width, int height, {Uint8List? pixels}) {
  Uint8List part(String type, List<int> content) {
    final body = [...ascii.encode(type), ...content];
    return Uint8List.fromList([..._number(content.length), ...body, ..._number(getCrc32(body))]);
  }

  final rows = BytesBuilder();
  for (var y = 0; y < height; y++) {
    rows
      ..addByte(0)
      ..add(
        pixels == null
            ? (Uint8List(width * 3)..fillRange(0, width * 3, 255))
            : Uint8List.sublistView(pixels, y * width * 3, (y + 1) * width * 3),
      );
  }
  return Uint8List.fromList([
    ...[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A],
    ...part('IHDR', [..._number(width), ..._number(height), 8, 2, 0, 0, 0]),
    ...part('IDAT', const ZLibEncoder().encodeBytes(rows.takeBytes())),
    ...part('IEND', const []),
  ]);
}

List<int> _number(int number) => [
  for (final shift in [24, 16, 8, 0]) number >> shift & 0xFF,
];
