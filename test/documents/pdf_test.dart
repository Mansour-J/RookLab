import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/printed_document.dart';

import '../support/documents.dart';

late Directory _folder;

Future<PrintedDocument> _open(Uint8List bytes) async {
  final file = File('${_folder.path}/Büch ♞.pdf')..writeAsBytesSync(bytes);
  final document = await openPrinted(file.path, DocumentFormat.pdf);
  addTearDown(document.close);
  return document;
}

Matcher _fails(DocumentProblem problem) =>
    throwsA(isA<DocumentException>().having((it) => it.problem, 'problem', problem));

void main() {
  setUp(() {
    _folder = Directory.systemTemp.createTempSync('rooklab_test_');
    addTearDown(() => _folder.deleteSync(recursive: true));
  });

  test('knows a file by its beginning', () {
    DocumentFormat? of(List<int> start) => DocumentFormat.of(Uint8List.fromList(start));
    expect(of(makePdf([pdfPage()])), DocumentFormat.pdf);
    expect(
      of([
        ...'junk\n'.codeUnits,
        ...makePdf([pdfPage()]),
      ]),
      DocumentFormat.pdf,
    );
    expect(of('PK\x03\x04…'.codeUnits), DocumentFormat.epub);
    expect(of('AT&TFORM'.codeUnits), DocumentFormat.djvu);
    expect(of('1. e4 e5 *'.codeUnits), isNull);
    expect(of([]), isNull);
  });

  test('says what is wrong, for whoever looks for a mistake', () async {
    expect(
      '${const DocumentException(DocumentProblem.damaged, 'No end')}',
      'DocumentException: damaged (No end)',
    );
    expect('${const DocumentException(DocumentProblem.isLocked)}', 'DocumentException: isLocked');
    // A mistake in RookLab is not the fault of the file.
    await expectLater(openPrinted('book.epub', DocumentFormat.epub), throwsStateError);
  });

  test('has the pages, their sizes, the contents and the title of a PDF', () async {
    final document = await _open(
      makePdf(
        [pdfPage(), pdfPage(size: const Size(600, 300)), pdfPage()],
        title: 'The Rook',
        chapters: [('Beginning', 1), ('End', 3)],
      ),
    );
    expect(document.title, 'The Rook');
    expect(document.length, 3);
    expect(document.sizeOf(2), const Size(600, 300));
    expect(document.chapters, [
      (title: 'Beginning', page: 1, depth: 0),
      (title: 'End', page: 3, depth: 0),
    ]);
  });

  test('draws a page, or a part of it', () async {
    final document = await _open(
      makePdf([
        pdfPage(areas: const [Rect.fromLTWH(0, 0, 200, 300)]),
      ]),
    );
    final whole = (await document.draw(1, width: 40, height: 60))!;
    expect(whole, hasLength(40 * 60 * 4));
    expect(whole.sublist(0, 4), [0, 0, 0, 255], reason: 'the black area');
    expect(whole.sublist(whole.length - 4), [255, 255, 255, 255], reason: 'the paper');
    final part = (await document.draw(
      1,
      width: 400,
      height: 600,
      part: (left: 199, top: 0, width: 2, height: 1),
    ))!;
    expect(part, [0, 0, 0, 255, 255, 255, 255, 255]);
  });

  test('has the text of a page', () async {
    final document = await _open(makePdf([pdfPage(text: 'White to move'), pdfPage()]));
    expect(await document.textOf(1), 'White to move');
    expect(await document.textOf(2), '');
  });

  test('draws what somebody waits for first, and nothing that nobody wants any more', () async {
    final document = await _open(makePdf([pdfPage(), pdfPage(), pdfPage(), pdfPage()]));
    final order = <int>[];
    Future<void> draw(int page, {bool isInBackground = false, bool isWanted = true}) async {
      final pixels = await document.draw(
        page,
        width: 4,
        height: 6,
        isInBackground: isInBackground,
        isWanted: () => isWanted,
      );
      if (pixels != null) order.add(page);
    }

    await Future.wait([draw(1), draw(2, isInBackground: true), draw(3, isWanted: false), draw(4)]);
    expect(order, [1, 4, 2]);
  });

  test('contents that never end do no harm', () async {
    final document = await _open(
      makePdf([pdfPage()], chapters: [('One', 1), ('Two', 1)], hasLoop: true),
    );
    expect(document.chapters, hasLength(2));
  });

  test('a page with an absurd size gets a usual one', () async {
    final document = await _open(makePdf([pdfPage(size: const Size(5, 14000))]));
    expect(document.sizeOf(1), const Size(612, 792));
  });

  test('says what is wrong with a file', () async {
    await expectLater(_open(Uint8List.fromList('%PDF-1.4 nothing'.codeUnits)), _fails(.damaged));
    await expectLater(_open(makePdf([])), _fails(.damaged));
    await expectLater(openPrinted('${_folder.path}/no.pdf', .pdf), _fails(.missing));
  });

  test('is silent after it was closed', () async {
    final document = await _open(makePdf([pdfPage(text: 'Hello')]));
    final drawing = document.draw(1, width: 4, height: 6);
    await document.close();
    expect(await drawing, isNotNull);
    expect(await document.draw(1, width: 4, height: 6), isNull);
    expect(await document.textOf(1), '');
  });

  test('a page is never drawn with more pixels than there is memory for', () {
    expect(pixelsFor(const Size(400, 600), longest: 1200), (width: 800, height: 1200));
    expect(pixelsFor(const Size(1, 20), longest: 10), (width: 1, height: 10));
  });
}
