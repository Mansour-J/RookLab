import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

/// A page of a PDF that a test makes.
typedef PdfPage = ({
  Size size,

  /// Black areas, from the top left.
  List<Rect> areas,
  String text,
  List<PdfLine> lines,
  List<PdfPicture> pictures,
});

/// A line of text, with the place where it begins on the page.
typedef PdfLine = ({double x, double y, double size, String text});

/// Three bytes for each point.
typedef PdfPicture = ({Rect area, int width, int height, Uint8List pixels});

PdfPage pdfPage({
  Size size = const Size(400, 600),
  List<Rect> areas = const [],
  String text = '',
  List<PdfLine> lines = const [],
  List<PdfPicture> pictures = const [],
}) => (size: size, areas: areas, text: text, lines: lines, pictures: pictures);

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
  final pictures = [for (final page in pages) ...page.pictures];
  int picture(PdfPicture it) => first + pages.length * 2 + chapters.length + pictures.indexOf(it);
  final objects = <String>[
    '<< /Type /Catalog /Pages 2 0 R ${chapters.isEmpty ? '' : '/Outlines 5 0 R'} >>',
    '<< /Type /Pages /Count ${pages.length} /Kids [${[for (var i = 0; i < pages.length; i++) '${page(i)} 0 R'].join(' ')}] >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< ${title == null ? '' : '/Title ($title)'} >>',
    chapters.isEmpty
        ? '<< >>'
        : '<< /Type /Outlines /First ${chapter(0)} 0 R /Last ${chapter(chapters.length - 1)} 0 R >>',
    for (final (index, (:size, :areas, :text, :lines, pictures: shown)) in pages.indexed) ...[
      '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 ${size.width} ${size.height}] '
          '/Resources << /Font << /F1 3 0 R >> '
          '/XObject << ${[for (final it in shown) '/P${picture(it)} ${picture(it)} 0 R'].join(' ')} >> >> '
          '/Contents ${page(index) + 1} 0 R >>',
      _stream(
        [
          for (final area in areas)
            '${area.left} ${size.height - area.bottom} ${area.width} ${area.height} re f',
          if (text.isNotEmpty) 'BT /F1 18 Tf 40 ${size.height - 60} Td ($text) Tj ET',
          for (final line in lines)
            'BT /F1 ${line.size} Tf ${line.x} ${size.height - line.y} Td (${line.text}) Tj ET',
          for (final it in shown)
            'q ${it.area.width} 0 0 ${it.area.height} ${it.area.left} '
                '${size.height - it.area.bottom} cm /P${picture(it)} Do Q',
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
    for (final (area: _, :width, :height, :pixels) in pictures)
      '<< /Type /XObject /Subtype /Image /Width $width /Height $height /ColorSpace /DeviceRGB '
          '/BitsPerComponent 8 /Length ${pixels.length} >>\nstream\n${latin1.decode(pixels)}\nendstream',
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
