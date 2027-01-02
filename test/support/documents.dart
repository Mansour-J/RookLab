import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

/// A page of a PDF that a test makes.
typedef PdfPage = ({
  Size size,

  /// Black areas, from the top left.
  List<Rect> areas,
  String text,
});

PdfPage pdfPage({
  Size size = const Size(400, 600),
  List<Rect> areas = const [],
  String text = '',
}) => (size: size, areas: areas, text: text);

/// Writes a small PDF. The [chapters] are the titles and the pages that they lead to, and with [hasLoop] the contents
/// never end.
Uint8List makePdf(
  List<PdfPage> pages, {
  String? title,
  List<(String, int)> chapters = const [],
  bool hasLoop = false,
}) {
  // 1 is the catalogue, 2 the pages, 3 the font, 4 the facts, 5 the contents.
  const first = 6;
  int page(int index) => first + index * 2;
  int chapter(int index) => first + pages.length * 2 + index;
  final objects = <String>[
    '<< /Type /Catalog /Pages 2 0 R ${chapters.isEmpty ? '' : '/Outlines 5 0 R'} >>',
    '<< /Type /Pages /Count ${pages.length} /Kids [${[for (var i = 0; i < pages.length; i++) '${page(i)} 0 R'].join(' ')}] >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< ${title == null ? '' : '/Title ($title)'} >>',
    chapters.isEmpty
        ? '<< >>'
        : '<< /Type /Outlines /First ${chapter(0)} 0 R /Last ${chapter(chapters.length - 1)} 0 R >>',
    for (final (index, (:size, :areas, :text)) in pages.indexed) ...[
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${size.width} ${size.height}] '
          '/Resources << /Font << /F1 3 0 R >> >> /Contents ${page(index) + 1} 0 R >>',
      _stream(
        [
          for (final area in areas)
            '${area.left} ${size.height - area.bottom} ${area.width} ${area.height} re f',
          if (text.isNotEmpty) 'BT /F1 18 Tf 40 ${size.height - 60} Td ($text) Tj ET',
        ].join('\n'),
      ),
    ],
    for (final (index, (name, target)) in chapters.indexed)
      '<< /Title ($name) /Parent 5 0 R /Dest [${page(target - 1)} 0 R /Fit] '
          '${index + 1 < chapters.length
              ? '/Next ${chapter(index + 1)} 0 R'
              : hasLoop
              ? '/Next ${chapter(0)} 0 R'
              : ''} >>',
  ];
  final file = StringBuffer('%PDF-1.4\n');
  final places = <int>[];
  for (final (index, object) in objects.indexed) {
    places.add(file.length);
    file.write('${index + 1} 0 obj\n$object\nendobj\n');
  }
  final table = file.length;
  file
    ..write('xref\n0 ${objects.length + 1}\n0000000000 65535 f \n')
    ..writeAll([for (final place in places) '${'$place'.padLeft(10, '0')} 00000 n \n'])
    ..write('trailer << /Size ${objects.length + 1} /Root 1 0 R /Info 4 0 R >>\n')
    ..write('startxref\n$table\n%%EOF\n');
  return latin1.encode(file.toString());
}

String _stream(String content) => '<< /Length ${content.length} >>\nstream\n$content\nendstream';
