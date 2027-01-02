import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show PictureRecorder;

import 'package:dartchess/dartchess.dart' show Piece, Role, Side;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:rooklab/sheets/make_sheet.dart';
import 'package:rooklab/sheets/paper.dart';
import 'package:rooklab/sheets/sheet.dart';
import 'package:rooklab/sheets/sheet_fonts.dart';
import 'package:rooklab/sheets/sheet_page.dart';
import 'package:rooklab/sheets/sheet_painter.dart';

import '../support/sheets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(initializeDateFormatting);

  final entries = [
    entryOf(mateInOne),
    entryOf(backRank, title: 'Why 王 needs air'),
    entryOf('[FEN "rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1"]\n\n1. e4 *'),
  ];

  test('A sheet is a PDF with all its pages, its title and the letters', () async {
    final bytes = await makeSheetPdf(
      entries,
      const SheetOptions(perPage: 1, header: 'Tactics', showsPlayers: true),
      paper: Paper.a4,
    );
    final file = latin1.decode(bytes);
    expect(file, startsWith('%PDF-'));
    expect(RegExp(r'/Type\s*/Page\b').allMatches(file), hasLength(4));
    expect(file, contains('/FontFile2'));
    // A word that our fonts cannot write is a picture.
    expect(file, contains('/Subtype/Image'));
    // A PDF can be sent to somebody, so it should not be large.
    expect(bytes.length, lessThan(100 * 1024));
  });

  test('The pages have the size of the paper', () async {
    Future<String> sheetOn(Paper paper) async =>
        latin1.decode(await makeSheetPdf(entries, const SheetOptions(), paper: paper));
    expect(await sheetOn(Paper.a4), contains('/MediaBox[0 0 595.28 841.89]'));
    expect(await sheetOn(Paper.letter), contains('/MediaBox[0 0 612 792]'));
  });

  test('Words that our fonts do not have are drawn once, and have their width', () async {
    final fonts = await SheetFonts.load();
    await makeSheetPages(entries, const SheetOptions(), paper: Paper.a4, fonts: fonts);
    expect(fonts.missing, isEmpty);
    expect(fonts.drawn.keys, ['王']);
    final word = fonts.drawn.values.single;
    expect(fonts.widthOf('王', 10), word.width * 10);
    expect(word.pixels.length, word.pixelWidth * word.pixelHeight * 4);
    expect(word.ascent, inExclusiveRange(0, word.height));
  });

  test('Letters with accents and pieces are in our fonts', () async {
    final fonts = await SheetFonts.load();
    for (final word in ['Móricz', 'Šimánek', 'Łódź', '♛xf7#', '1…', 'e8=♛+']) {
      expect(fonts.runsOf(word), isNotNull, reason: word);
    }
    expect(fonts.runsOf('1.♛d4'), hasLength(3));
    // An accent of its own has to be put over its letter, which only the system can do.
    expect(fonts.runsOf('e\u0301'), isNull);
  });

  testWidgets('The preview has the pieces, the letters and the squares', (tester) async {
    final page = SheetPage(const Size(200, 100), [
      const SheetBox(Rect.fromLTWH(0, 0, 100, 100), fill: 0, stroke: 1),
      const SheetBox(Rect.fromLTWH(100, 0, 100, 100), stroke: 1),
      const SheetLine(Offset(110, 50), Offset(190, 50), width: 4),
      const SheetText('Chess', start: Offset(110, 30), size: 20, isBold: true),
    ]);
    late ByteData pixels;
    await tester.runAsync(() async {
      final recorder = PictureRecorder();
      SheetPainter(page).paint(Canvas(recorder), const Size(400, 200));
      final image = await recorder.endRecording().toImage(400, 200);
      pixels = (await image.toByteData())!;
      image.dispose();
    });
    int redAt(int x, int y) => pixels.getUint8((y * 400 + x) * 4);
    // Everything is twice as large as on the page.
    expect(redAt(100, 100), 0);
    expect(redAt(300, 100), 0);
    expect(redAt(300, 150), 255);
    final text = [for (var x = 220; x < 300; x++) redAt(x, 50)];
    expect(text.any((red) => red < 100), isTrue);

    expect(SheetPainter(page).shouldRepaint(SheetPainter(page)), isFalse);
    expect(SheetPainter(page).shouldRepaint(const SheetPainter(SheetPage(Size.zero, []))), isTrue);
  });

  test('Countries have the paper that is usual there', () {
    expect(Paper.usualIn('NZ'), Paper.a4);
    expect(Paper.usualIn('US'), Paper.letter);
    expect(Paper.usualIn(null), Paper.a4);
  });

  testWidgets('Every piece looks different on paper', (tester) async {
    final looks = <String>{};
    await tester.runAsync(() async {
      for (final role in Role.values) {
        for (final side in Side.values) {
          final recorder = PictureRecorder();
          paintPiece(Canvas(recorder), Piece(color: side, role: role));
          final image = await recorder.endRecording().toImage(45, 45);
          looks.add(base64.encode((await image.toByteData())!.buffer.asUint8List()));
          image.dispose();
        }
      }
    });
    expect(looks, hasLength(12));
  });
}
