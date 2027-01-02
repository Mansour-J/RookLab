import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:archive/archive.dart' show getCrc32;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/documents/djvu/bzz.dart';
import 'package:rooklab/documents/djvu/djvu_pages.dart';
import 'package:rooklab/documents/djvu/jb2.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/printed_document.dart';
import 'package:rooklab/scanner/picture.dart';

import '../support/djvu_books.dart';

late Directory _folder;

String _write(Uint8List bytes) =>
    (File('${_folder.path}/Büch ♞.djvu')..writeAsBytesSync(bytes)).path;

Future<PrintedDocument> _open(Uint8List bytes) async {
  final document = await openPrinted(_write(bytes), DocumentFormat.djvu);
  addTearDown(document.close);
  return document;
}

/// The same in this isolate, where nothing but the file is between the test and the decoder.
DjvuPages _read(Uint8List bytes) {
  final pages = DjvuPages.open(_write(bytes));
  addTearDown(pages.close);
  return pages;
}

Uint8List _draw(DjvuPages pages, int page, int width, int height, [PagePart? part]) => pages.draw(
  page,
  width: width,
  height: height,
  part: part ?? (left: 0, top: 0, width: width, height: height),
);

/// What is black, as letters.
List<String> _letters(Uint8List pixels, int width) => [
  for (var row = 0; row < pixels.length; row += width * 4)
    [for (var x = 0; x < width; x++) pixels[row + x * 4] < 128 ? 'x' : '.'].join(),
];

List<int> _pixel(Uint8List pixels, int width, int x, int y) =>
    pixels.sublist((y * width + x) * 4, (y * width + x) * 4 + 4);

/// How far the pixels are from the picture that they should show, on average.
double _distance(Uint8List pixels, int width, int height) {
  var sum = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final wanted = colourAt(x, y, width, height);
      for (var i = 0; i < 3; i++) {
        sum += (pixels[(y * width + x) * 4 + i] - wanted[i]).abs();
      }
    }
  }
  return sum / (width * height * 3);
}

Uint8List _rgb(Uint8List pixels) => Uint8List.fromList([
  for (var i = 0; i < pixels.length; i++)
    if (i % 4 != 3) pixels[i],
]);

Uint8List _inkChunk(Jb2Writer writer) => djvuChunk('Sjbz', writer.finish());

Uint8List _waveChunk(String data, {String name = 'BG44'}) => djvuChunk(name, base64.decode(data));

/// A page with one rook on it.
List<Uint8List> _rookPage({int turned = 1, List<Uint8List> more = const []}) => [
  djvuInfo(8, 6, turned: turned),
  _inkChunk(Jb2Writer(8, 6)..print(_rook, left: 1, top: 0)),
  ...more,
];

final _rook = inkOf(['x.x.x', 'xxxxx', '.xxx.', 'xxxxx']);

Matcher _fails(DocumentProblem problem) =>
    throwsA(isA<DocumentException>().having((it) => it.problem, 'problem', problem));

void main() {
  setUp(() {
    _folder = Directory.systemTemp.createTempSync('rooklab_test_');
    addTearDown(() => _folder.deleteSync(recursive: true));
  });

  test('has the pages, their sizes, the contents, the text and the title of a DjVu file', () async {
    final document = await _open(
      makeDjvuBook(
        [
          (
            id: 'notes.iff',
            chunks: [
              djvuChunk('ANTa', '(zoom page) (metadata (title "The \\"Rook\\""))'.codeUnits),
            ],
          ),
          (
            id: 'one.djvu',
            chunks: _rookPage(
              more: [
                djvuChunk('INCL', 'notes.iff'.codeUnits),
                djvuText('1. e4 is a line.\x0B2. Löwe'),
              ],
            ),
          ),
          (id: 'two.djvu', chunks: [djvuInfo(300, 150), djvuText('Page two', isPacked: false)]),
          (id: 'three.djvu', chunks: [djvuInfo(300, 150, turned: 6, dotsPerInch: 0)]),
        ],
        outline: djvuOutline([
          (title: 'Openings', link: '#one.djvu', parts: 2),
          (title: 'The  Löwe', link: '#2', parts: 1),
          (title: 'Deeper', link: '#three.djvu', parts: 0),
          (title: 'No page', link: '', parts: 0),
          (title: 'The web', link: 'https://example.com', parts: 0),
          (title: 'Far', link: '#99', parts: 0),
          (title: 'End', link: '#3', parts: 0),
        ]),
      ),
    );
    expect(document.title, 'The "Rook"');
    expect(document.length, 3);
    expect(document.sizeOf(2), const Size(216, 108));
    expect(document.sizeOf(3), const Size(36, 72), reason: 'turned, with 300 dots for each inch');
    expect(document.chapters, [
      (title: 'Openings', page: 1, depth: 0),
      (title: 'The Löwe', page: 2, depth: 1),
      (title: 'Deeper', page: 3, depth: 2),
      (title: 'End', page: 3, depth: 0),
    ]);
    expect(await document.textOf(1), '1. e4 is a line.\n2. Löwe');
    expect(await document.textOf(2), 'Page two');
    expect(await document.textOf(3), '');
    expect(_letters((await document.draw(1, width: 8, height: 6))!, 8), [
      '.x.x.x..',
      '.xxxxx..',
      '..xxx...',
      '.xxxxx..',
      '........',
      '........',
    ]);
    final picture = (await document.picturesOf(1).single)!;
    expect(math.max(picture.width, picture.height), Picture.longestSide);
    expect(picture.width / picture.height, closeTo(8 / 6, 0.01));
    expect(
      (await document.draw(2, width: 4, height: 2))!.every((it) => it == 255),
      isTrue,
      reason: 'a page without anything is white',
    );
  });

  test('opens a file with a single page', () {
    final pages = _read(makeDjvu(_rookPage()));
    expect(pages.title, isNull);
    expect(pages.chapters, isEmpty);
    expect(pages.sizes, hasLength(1));
    expect(pages.textOf(1), '');
  });

  test('unpacks texts of every kind', () {
    final random = math.Random(1);
    for (final text in [
      [65],
      utf8.encode('abracadabra'),
      List.filled(3000, 7),
      List.generate(3000, (_) => random.nextInt(256)),
      // Letters that come again and again, until their weights have to be made smaller.
      List.generate(3000, (i) => 'the rook takes '.codeUnitAt(i % 15)),
    ]) {
      expect(unpackBzz(packBzz(text)), text);
    }
  });

  test('draws ink in every way that a page can have it', () {
    final bishop = inkOf(['..x...', '.xxx..', '.xxx..', 'xxxxxx']);
    final dots = inkWhere(21, 5, (x, y) => (x * 7 + y * 3) % 5 < 2);
    final framed = inkOf(['.......', '..xxx..', '..x.x..', '.......']);
    final shared =
        (Jb2Writer(0, 0)
              ..keep(_rook)
              ..keep(bishop, like: 0)
              ..keep(framed))
            .finish();
    final shapes = readJb2Dictionary(shared);
    expect(shapes, hasLength(3));

    final writer = Jb2Writer(40, 30, shared: shapes)
      ..comment('Made by RookLab')
      ..print(dots, left: 2, top: 1)
      ..print(_rook, left: 25, top: 2, isNewLine: false)
      ..print(bishop, left: 32, top: 2, like: 4, isNewLine: false)
      ..printAgain(0, left: 1, top: 10)
      ..forgetNumbers()
      ..printAgain(1, left: 8, top: 10, isNewLine: false)
      ..printAgain(2, left: 15, top: 10, isNewLine: false)
      ..print(framed, left: 22, top: 10, isKept: false, isNewLine: false)
      ..print(_rook, left: 30, top: 10, like: 5, isKept: false)
      ..printPicture(dots, left: 3, top: 20)
      // Not all of these are on the page.
      ..print(_rook, left: -2, top: 26)
      ..print(_rook, left: 37, top: 25)
      ..print(dots, left: 25, top: -2)
      ..print(dots, left: 5, top: 35);
    final wanted = List.generate(30, (_) => List.filled(40, '.'));
    for (final (shape, left, top) in [
      (dots, 2, 1),
      (_rook, 25, 2),
      (bishop, 32, 2),
      (_rook, 1, 10),
      (bishop, 8, 10),
      (framed, 15, 10), //
      (framed, 22, 10),
      (_rook, 30, 10),
      (dots, 3, 20),
      (_rook, -2, 26),
      (_rook, 37, 25),
      (dots, 25, -2),
    ]) {
      for (var y = 0; y < shape.height; y++) {
        for (var x = 0; x < shape.width; x++) {
          final isOnPage = x + left >= 0 && x + left < 40 && y + top >= 0 && y + top < 30;
          if (isOnPage && shape.isBlack(x, y)) wanted[y + top][x + left] = 'x';
        }
      }
    }
    final pages = _read(
      makeDjvuBook([
        (id: 'shapes', chunks: [djvuChunk('Djbz', shared)]),
        for (final id in ['one', 'two'])
          (
            id: id,
            chunks: [djvuInfo(40, 30), djvuChunk('INCL', 'shapes'.codeUnits), _inkChunk(writer)],
          ),
      ]),
    );
    for (final page in [1, 2]) {
      expect(_letters(_draw(pages, page, 40, 30), 40), [for (final row in wanted) row.join()]);
    }
  });

  test('draws page after page, each with very many letters', () {
    final random = math.Random(4);
    List<Shape> letters() => [
      for (var i = 0; i < 40; i++)
        inkWhere(3 + random.nextInt(30), 3 + random.nextInt(30), (_, _) => random.nextInt(3) == 0),
    ];
    final parts = <({String id, List<Uint8List> chunks})>[];
    final wanted = <List<String>>[];
    for (var page = 1; page <= 4; page++) {
      final own = letters();
      final shared = Jb2Writer(0, 0);
      own.forEach(shared.keep);
      parts.add((id: 'shapes$page', chunks: [djvuChunk('Djbz', shared.finish())]));
      final writer = Jb2Writer(300, 400, shared: own);
      final sheet = List.generate(400, (_) => List.filled(300, '.'));
      for (var i = 0; i < 1000; i++) {
        final number = random.nextInt(own.length);
        final (left, top) = (random.nextInt(270), random.nextInt(370));
        writer.printAgain(number, left: left, top: top, isNewLine: random.nextInt(5) == 0);
        final shape = own[number];
        for (var y = 0; y < shape.height; y++) {
          for (var x = 0; x < shape.width; x++) {
            if (shape.isBlack(x, y)) sheet[top + y][left + x] = 'x';
          }
        }
      }
      wanted.add([for (final row in sheet) row.join()]);
      parts.add((
        id: 'page$page',
        chunks: [djvuInfo(300, 400), djvuChunk('INCL', 'shapes$page'.codeUnits), _inkChunk(writer)],
      ));
    }
    final pages = _read(makeDjvuBook(parts));
    for (final page in [1, 2, 3, 4, 3, 1]) {
      expect(_letters(_draw(pages, page, 300, 400), 300), wanted[page - 1], reason: 'page $page');
    }
  });

  test('draws a page in any size, and in parts', () {
    final pages = _read(
      makeDjvu([
        djvuInfo(40, 20),
        _inkChunk(Jb2Writer(40, 20)..print(inkWhere(20, 10, (_, _) => true), left: 0, top: 0)),
      ]),
    );
    final small = _draw(pages, 1, 4, 2);
    expect(_letters(small, 4), ['xx..', '....']);
    final shared = _draw(pages, 1, 8, 1);
    expect(_pixel(shared, 8, 0, 0), [128, 128, 128, 255], reason: 'half of it is black');
    expect(_pixel(shared, 8, 4, 0), [255, 255, 255, 255]);
    final large = _draw(pages, 1, 400, 200);
    expect(_pixel(large, 400, 199, 99), [0, 0, 0, 255]);
    expect(_pixel(large, 400, 200, 99), [255, 255, 255, 255]);
    expect(_pixel(large, 400, 199, 100), [255, 255, 255, 255]);
    expect(_letters(_draw(pages, 1, 400, 200, (left: 197, top: 98, width: 6, height: 4)), 6), [
      'xxx...',
      'xxx...',
      '......',
      '......',
    ]);
  });

  test('turns a page as it says', () {
    List<String> drawn(int turned, {PagePart? part}) {
      final pages = _read(makeDjvu(_rookPage(turned: turned)));
      final Size(:width, :height) = pages.sizes.single;
      expect(width < height, turned > 4);
      final (w, h) = turned > 4 ? (6, 8) : (8, 6);
      return _letters(_draw(pages, 1, w, h, part), part?.width ?? w);
    }

    expect(drawn(6), [
      '......',
      '......',
      'xx.x..',
      '.xxx..',
      'xxxx..',
      '.xxx..',
      'xx.x..',
      '......',
    ]);
    expect(drawn(5), [
      '......',
      '..x.xx',
      '..xxx.',
      '..xxxx',
      '..xxx.',
      '..x.xx',
      '......',
      '......',
    ]);
    expect(drawn(2), ['........', '........', '..xxxxx.', '...xxx..', '..xxxxx.', '..x.x.x.']);
    const part = (left: 1, top: 2, width: 3, height: 2);
    for (final turned in [1, 2, 5, 6]) {
      final whole = drawn(turned);
      expect(drawn(turned, part: part), [
        for (final row in whole.skip(2).take(2)) row.substring(1, 4),
      ]);
    }
  });

  test('draws pictures as DjVuLibre does', () {
    final pages = _read(
      makeDjvuBook([
        (
          id: 'colour',
          chunks: [djvuInfo(160, 130), for (final data in colourWaves) _waveChunk(data)],
        ),
        (id: 'grey', chunks: [djvuInfo(160, 130), _waveChunk(greyWaves)]),
      ]),
    );
    final colour = _draw(pages, 1, 160, 130);
    expect(_distance(colour, 160, 130), lessThan(4));
    // These are from what `ddjvu` of version 3.5.28 writes.
    expect(getCrc32(_rgb(colour)), 0x73526c82);
    final grey = _draw(pages, 2, 160, 130);
    expect(getCrc32(_rgb(grey)), 0x4c3a2061);

    // In other sizes, it still has to be the same picture.
    for (final (width, height) in [(80, 65), (40, 33), (16, 13), (400, 325)]) {
      expect(
        _distance(_draw(pages, 1, width, height), width, height),
        lessThan(7),
        reason: '$width',
      );
    }
    final part = _draw(pages, 1, 400, 325, (left: 100, top: 200, width: 50, height: 20));
    final whole = _draw(pages, 1, 400, 325);
    expect(_pixel(part, 50, 7, 9), _pixel(whole, 400, 107, 209));
  });

  test('puts ink in colours over a picture that has fewer points', () {
    const places = [(60, 60), (240, 60), (420, 330)];
    final writer = Jb2Writer(480, 390)..keep(inkWhere(20, 20, (_, _) => true));
    for (final (x, y) in places) {
      writer.printAgain(0, left: x - 10, top: y - 10);
    }
    final ink = _inkChunk(writer);
    Uint8List drawn(List<Uint8List> more) =>
        _draw(_read(makeDjvu([djvuInfo(480, 390), ink, ...more])), 1, 480, 390);
    List<List<int>> blocks(Uint8List pixels) => [
      for (final (x, y) in places) _pixel(pixels, 480, x, y).sublist(0, 3),
    ];
    Matcher isLike(List<int> colour) => pairwiseCompare<int, int>(
      colour,
      (wanted, given) => (wanted - given).abs() <= 6,
      'is nearly',
    );

    final pixels = drawn([
      djvuPalette([0xC81020, 0x1020C8], [0, 1, 0]),
      _waveChunk(colourWaves[0]),
      _waveChunk(colourWaves[1]),
      _waveChunk(colourWaves[2]),
    ]);
    expect(blocks(pixels), [
      [0xC8, 0x10, 0x20],
      [0x10, 0x20, 0xC8],
      [0xC8, 0x10, 0x20],
    ]);
    for (final (x, y) in [(20, 20), (240, 195), (450, 180), (180, 370)]) {
      expect(_pixel(pixels, 480, x, y).take(3), isLike(colourAt(x, y, 480, 390)), reason: '$x, $y');
    }

    expect(
      blocks(
        drawn([
          djvuPalette([0x102030]),
        ]),
      ),
      everyElement([0x10, 0x20, 0x30]),
    );
    expect(
      blocks(
        drawn([
          djvuPalette([0x102030], [7]),
        ]),
      ),
      [
        [0, 0, 0],
        [0x10, 0x20, 0x30],
        [0x10, 0x20, 0x30],
      ],
      reason: 'black is better than nothing for a colour that is not there',
    );
    final stretched = blocks(drawn([_waveChunk(colourWaves[0], name: 'FG44')]));
    for (final (i, (x, y)) in places.indexed) {
      final wanted = colourAt(x, y, 480, 390);
      for (var channel = 0; channel < 3; channel++) {
        expect(stretched[i][channel], closeTo(wanted[channel], 12));
      }
    }
  });

  group('a damaged file', () {
    final book = makeDjvuBook([
      (id: 'shapes', chunks: [djvuChunk('Djbz', (Jb2Writer(0, 0)..keep(_rook)).finish())]),
      (
        id: 'one',
        chunks: [
          djvuInfo(160, 130),
          djvuChunk('INCL', 'shapes'.codeUnits),
          _inkChunk(Jb2Writer(160, 130, shared: [_rook])..printAgain(0, left: 5, top: 5)),
          djvuPalette([0xC81020, 0x1020C8], [1]),
          _waveChunk(colourWaves[0]),
          _waveChunk(colourWaves[1]),
          djvuText('Some text'),
        ],
      ),
      (id: 'two', chunks: _rookPage()),
    ], outline: djvuOutline([(title: 'Start', link: '#1', parts: 0)]));

    /// Uses all of a file, and returns how many pages could be drawn.
    int use(Uint8List bytes) {
      final DjvuPages pages;
      try {
        pages = DjvuPages.open(_write(bytes));
      } on DocumentException {
        return 0;
      }
      var drawn = 0;
      expect((pages.title, pages.chapters), isNotNull);
      for (var page = 1; page <= pages.sizes.length; page++) {
        try {
          pages.textOf(page);
          _draw(pages, page, 50, 50);
          drawn++;
        } on DocumentException {
          continue;
        }
      }
      pages.close();
      return drawn;
    }

    test('has no end, or not all of it', () {
      expect(use(book), 2);
      // What is most likely can be missing at the end, because a reader knows it without that.
      for (var length = 0; length < book.length - 40; length += 7) {
        expect(use(Uint8List.sublistView(book, 0, length)), lessThan(2));
      }
    });

    test('has something wrong in it', () {
      final random = math.Random(3);
      for (var i = 0; i < 400; i++) {
        final bytes = Uint8List.fromList(book);
        for (var j = 0; j < 1 + i % 5; j++) {
          bytes[random.nextInt(bytes.length)] = random.nextInt(256);
        }
        // Whatever it does, it must not be another kind of error.
        expect(use(bytes), inInclusiveRange(0, 2));
      }
    });

    test('is not taken for a book', () async {
      for (final bytes in [
        utf8.encode('AT&TFORM'),
        djvuChunk('AT&T', [1, 2, 3]),
        // Pictures of their own, and a book whose pages are in other files.
        Uint8List.fromList([...'AT&T'.codeUnits, ...djvuChunk('FORM', 'PM44'.codeUnits)]),
        Uint8List.fromList([...'AT&T'.codeUnits, ...djvuChunk('FORM', 'DJVM'.codeUnits)]),
        makeDjvuBook([(id: 'one', chunks: _rookPage())], isBundled: false),
        makeDjvuBook([
          (id: 'shapes', chunks: [djvuChunk('Djbz', [])]),
        ]),
      ]) {
        await expectLater(
          openPrinted(_write(bytes), DocumentFormat.djvu),
          _fails(DocumentProblem.damaged),
        );
      }
      await expectLater(
        openPrinted('${_folder.path}/gone.djvu', DocumentFormat.djvu),
        _fails(DocumentProblem.missing),
      );
    });

    test('still shows its other pages', () async {
      final document = await _open(
        makeDjvuBook([
          (id: 'one', chunks: _rookPage()),
          (id: 'two', chunks: [djvuInfo(0, 5)]),
          (id: 'three', chunks: [djvuInfo(5, 5), djvuChunk('INCL', 'gone'.codeUnits)]),
          (id: 'circle', chunks: [djvuChunk('INCL', 'circle'.codeUnits)]),
          (id: 'four', chunks: [djvuInfo(5, 5), djvuChunk('INCL', 'circle'.codeUnits)]),
          // Two ways to pack a picture that RookLab does not know, and a mask of another size.
          (
            id: 'five',
            chunks: [
              djvuInfo(5, 5),
              djvuChunk('Smmr', [1, 2]),
            ],
          ),
          (
            id: 'six',
            chunks: [
              djvuInfo(5, 5),
              djvuChunk('BGjp', [1, 2]),
            ],
          ),
          (id: 'seven', chunks: [djvuInfo(5, 5), _inkChunk(Jb2Writer(8, 6))]),
          (id: 'eight', chunks: [djvuInfo(160, 130), _waveChunk(colourWaves[1])]),
          (
            id: 'nine',
            chunks: [djvuInfo(160, 130), _waveChunk(colourWaves[0]), _waveChunk(colourWaves[2])],
          ),
          (
            id: 'ten',
            chunks: [
              djvuInfo(5, 5),
              djvuChunk('FGbz', [0, 0, 9]),
            ],
          ),
          (id: 'last', chunks: _rookPage()),
        ]),
      );
      expect(document.length, 11);
      for (var page = 1; page <= 11; page++) {
        final pixels = await document.draw(page, width: 20, height: 20);
        expect(pixels, page == 1 || page == 11 ? isNotNull : isNull, reason: 'page $page');
        expect(await document.textOf(page), '');
      }
    });
  });

  group('a file that is made to keep a reader busy', () {
    /// Draws it in the isolate, as the app does. That has to end soon, with or without a picture.
    Future<void> ends(List<Uint8List> chunks, {bool isDrawn = false}) async {
      final watch = Stopwatch()..start();
      final document = await _open(makeDjvu(chunks));
      await document.textOf(1);
      final pixels = await document.draw(1, width: 100, height: 100);
      expect(pixels, isDrawn ? isNotNull : isNull);
      expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
    }

    test('has a page that is larger than any', () => ends([djvuInfo(65535, 65535)]));

    test('has shapes that are larger than any', () async {
      for (final (width, height) in [(262142, 262142), (17000, 17000), (0, 262142), (262142, 0)]) {
        final ink = (Jb2Writer(5, 5)..comment('x')).finishInShape(width, height);
        await ends([djvuInfo(5, 5), djvuChunk('Sjbz', ink)]);
      }
    });

    test('has ink for a page that is larger than any', () async {
      for (final (width, height) in [(262142, 262142), (262142, 5), (5, 262142)]) {
        await ends([djvuInfo(5, 5), _inkChunk(Jb2Writer(width, height))]);
      }
    });

    test('has a large shape again and again', () async {
      final ink = Jb2Writer(9000, 9000)..print(Shape(9000, 1000), left: 0, top: 0);
      for (var i = 0; i < 3000; i++) {
        ink.printAgain(0, left: 0, top: 100);
      }
      await ends([djvuInfo(9000, 9000), _inkChunk(ink)]);
    });

    test('has a picture with more points than any', () async {
      List<int> start(int width, int height) => [
        0, 255, 1, 2, width >> 8, width & 0xFF, height >> 8, height & 0xFF, 0, //
      ];
      final nothing = List.filled(20000, 0xFF);
      await ends([
        djvuInfo(5, 5),
        djvuChunk('BG44', [...start(65535, 65535), ...nothing]),
      ]);
      await ends([
        djvuInfo(7000, 8000),
        djvuChunk('BG44', [...start(7000, 8000), ...nothing]),
      ], isDrawn: true);
      final random = math.Random(2);
      await ends([
        djvuInfo(7000, 8000),
        djvuChunk('BG44', [
          ...start(7000, 8000),
          for (var i = 0; i < 300000; i++) random.nextInt(256),
        ]),
      ]);
    });

    test('has a text that never ends', () async {
      for (final (length, result) in [
        (4000000, returnsNormally),
        (9000000, _fails(DocumentProblem.damaged)),
      ]) {
        final zp = ZpEncoder();
        for (var i = 23; i >= 0; i--) {
          zp.encodeBit(length >> i & 1);
        }
        final text = endless(zp);
        final watch = Stopwatch()..start();
        final pages = _read(
          makeDjvu([
            djvuInfo(5, 5),
            djvuChunk('TXTz', text),
            for (var i = 0; i < 100; i++) djvuChunk('ANTz', text),
          ]),
        );
        expect(() => pages.textOf(1), result);
        expect(pages.title, isNull);
        expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
      }
    });
  });
}
