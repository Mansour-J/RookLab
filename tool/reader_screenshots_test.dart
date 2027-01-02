// Renders the reader of books with pages, to look at. It has files of its own, because these pages take real time.
//
//     flutter test tool/reader_screenshots_test.dart
//
// The pictures go to build/screenshots. As in screenshots_test.dart, this checks nothing.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/documents/printed_document.dart';
import 'package:rooklab/features/books/diagram_frame.dart';
import 'package:rooklab/features/books/printed_pages.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/storage/preferences.dart';

import '../test/flutter_test_config.dart';
import '../test/support/app.dart';
import '../test/support/djvu_books.dart';
import '../test/support/documents.dart';
import '../test/support/epub_books.dart';
import '../test/support/fake_book.dart';
import '../test/support/files.dart';
import '../test/support/printed_boards.dart';

const _positions = [
  '8/8/4k3/8/4PK2/8/8/8 w - - 0 1',
  '1K1k4/1P6/8/8/8/8/r7/2R5 w - - 0 1',
  'r1bqkbnr/pppp1ppp/2n5/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 0 1',
  '6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1',
];

const _words = [
  'The king is a strong piece in the ending, and it belongs in the middle of',
  'the board. In the diagram below White to move cannot make progress by',
  'pushing the pawn at once: the black king stands in front of it, and the',
  'two kings look at each other. Whoever has to move must give way.',
];

/// Where the boards are on every page.
const _areas = [Rect.fromLTWH(140, 170, 200, 200), Rect.fromLTWH(140, 460, 200, 200)];
const _size = Size(480, 720);

Future<Uint8List> _makeBook() async {
  final boards = <PdfPicture>[
    for (final (index, fen) in _positions.indexed)
      (
        area: _areas[index % 2],
        width: 480,
        height: 480,
        pixels: await rgbOf(await drawPrintedBoard(fen)),
      ),
  ];
  return makePdf(
    [
      for (var page = 1; page <= 24; page++)
        pdfPage(
          size: _size,
          lines: [
            if (page == 1)
              (x: 110, y: 120, size: 28, text: 'Endings for everyone')
            else
              (x: 48, y: 50, size: 18, text: '$page. The opposition'),
            for (final (index, line) in _words.indexed)
              (x: 48, y: 80 + index * 18, size: 11.5, text: line),
            for (final (index, line) in _words.indexed)
              (x: 48, y: 390 + index * 16, size: 11.5, text: line),
          ],
          pictures: page == 1
              ? [
                  (
                    area: const Rect.fromLTWH(110, 200, 260, 260),
                    width: 480,
                    height: 480,
                    pixels: boards[2].pixels,
                  ),
                ]
              : page.isEven
              ? boards.sublist(0, 2)
              : boards.sublist(2),
        ),
    ],
    title: 'Endings for everyone',
    chapters: [
      for (var page = 2; page < 24; page += 3) ('Chapter ${page ~/ 3 + 1}: The opposition', page),
    ],
  );
}

/// The page with the diagrams once more, as a program makes it that scans books: only its ink, in one file of DjVu.
Future<Uint8List> _makeScannedBook() async {
  const width = 1440, height = 2160;
  final file = File('${Directory.systemTemp.path}/scanned.pdf')
    ..writeAsBytesSync(await _makeBook());
  final book = await openPrinted(file.path, DocumentFormat.pdf);
  final pixels = (await book.draw(2, width: width, height: height))!;
  await book.close();
  final writer = Jb2Writer(width, height)
    ..print(
      // What is grey becomes dots, as in print.
      inkWhere(
        width,
        height,
        (x, y) => pixels[(y * width + x) * 4] < (x % 3 == 0 && y % 3 == 0 ? 220 : 128),
      ),
      left: 0,
      top: 0,
      isKept: false,
    );
  return makeDjvu([djvuInfo(width, height), djvuChunk('Sjbz', writer.finish())]);
}

/// A book whose text flows, with everything that can be in one.
Future<Uint8List> _makeTextBook() async {
  final board = await rgbOf(await drawPrintedBoard(_positions[2]));
  const rows = ['+ + + + ', ' + + + +', '+ + L + ', ' + + + +', '+ + Pk+ ', ' + + + +', '+ + + + '];
  final paragraph = _words.join(' ');
  return makeEpub(
    title: 'Openings in plain words',
    files: {'ruy.png': makePng(480, 480, pixels: board)},
    chapters: {
      'title.xhtml':
          '<h1>Openings in plain words</h1><p style="text-align: center">A book for everyone</p>',
      for (var chapter = 1; chapter <= 8; chapter++)
        'c$chapter.xhtml':
            '<h2>Chapter $chapter: The Ruy Lopez</h2><p>$paragraph</p>'
            '<p>It begins with <b>1. e4 e5 2. Nf3 Nc6 3. Bb5</b>, and <i>Black</i> has many answers.<sup><a href="#n">1</a></sup></p>'
            '<p><img src="ruy.png" alt="The Ruy Lopez"/></p>'
            '<h3>What both sides want</h3><ul><li>White attacks the knight, which protects the pawn.</li>'
            '<li>Black wants to <a href="c1.xhtml">castle</a> soon.</li></ul><p>$paragraph</p>'
            '<table><tr><th>Move</th><th>Name</th></tr><tr><td>3… a6</td><td>Morphy Defence</td></tr>'
            '<tr><td>3… Nf6</td><td>Berlin Defence</td></tr></table>'
            '<p>An ending that often comes from it:</p><p>${[' + + + +', ...rows].join('<br/>')}</p>'
            '<blockquote>$paragraph</blockquote><hr/><p id="n">1. Names are only names.</p>',
    },
    contents: [
      for (var chapter = 1; chapter <= 8; chapter++)
        '<li><a href="c$chapter.xhtml">Chapter $chapter</a></li>',
    ].join(),
  );
}

/// Knows where the boards are, because the pages of this book are all alike.
Future<List<FoundBoard>> _find(Picture picture) async {
  if (picture.width == picture.height) {
    return FakeBook(
      boards: {
        0: [printedBoard(_positions[2], area: const Rect.fromLTWH(0, 0, 1, 1))],
      },
    ).find(Picture(width: picture.width, height: picture.height, pixels: _noPage(picture)));
  }
  // The first page has another board, which covers the place where others have words.
  bool isInk(double x, double y) {
    final at = ((y * picture.height).round() * picture.width + (x * picture.width).round()) * 4;
    return picture.pixels[at] < 128;
  }

  final hasHigh = isInk(_areas[0].left / 480 + 0.0008, 300 / 720);
  if (!hasHigh) return const [];
  return [
    for (final (index, area) in _areas.indexed)
      (await FakeBook(
            boards: {
              0: [
                printedBoard(
                  _positions[index],
                  area: Rect.fromLTRB(
                    area.left / _size.width,
                    area.top / _size.height,
                    area.right / _size.width,
                    area.bottom / _size.height,
                  ),
                  certainty: 0.9,
                ),
              ],
            },
          ).find(Picture(width: picture.width, height: picture.height, pixels: _noPage(picture))))
          .single,
  ];
}

Uint8List _noPage(Picture picture) => Uint8List(picture.width * picture.height * 4);

void main() {
  setUpAll(() => testExecutable(() {}));

  for (final (screen, theme, textSize) in [
    (Screens.phone, 'light', 1.0),
    (Screens.phone, 'dark', 1.0),
    (Screens.smallPhone, 'light', 1.0),
    (Screens.phoneSideways, 'light', 1.0),
    (Screens.tablet, 'light', 1.0),
    (Screens.tablet, 'dark', 1.0),
    (Screens.tablet, 'light', 2.0),
    (Screens.desktop, 'light', 1.0),
    (Screens.desktop, 'dark', 1.0),
  ]) {
    final isDark = theme == 'dark';
    final prefix =
        'reader-${screen.width.toInt()}x${screen.height.toInt()}-$theme${textSize == 1 ? '' : '-large'}';
    testWidgets(prefix, (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = textSize;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      debugDisableShadows = false;
      if (screen == Screens.desktop) debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      useTemporaryFolder();
      storePreferences({
        PreferenceKey.themeMode.storageKey: theme,
        PreferenceKey.darkPages.storageKey: isDark ? 'on' : 'off',
      });
      await tester.startApp(
        screen: screen,
        onBoard: false,
        overrides: [findBoardsProvider.overrideWithValue(_find)],
      );
      ProviderContainer container() =>
          ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
      Future<String> add(Future<Uint8List> Function() make) async =>
          (await tester.runAsync(() async {
            final book = await make();
            final file = (name: 'book', open: () => Stream.value(book));
            return container().read(documentsProvider.notifier).add(file);
          }))!.id;
      final text = await add(_makeTextBook);
      final printed = await add(_makeBook);
      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
          await tester.pump(const Duration(milliseconds: 130));
        }
      }

      // Nothing settles here by itself while a file is opened.
      Future<void> open(String location) async {
        container().read(routerProvider).go(location);
        await settle();
      }

      await open('/books');
      await _save(tester, '$prefix-shelf');
      await open('/books/document/$printed?page=2');
      await _save(tester, '$prefix-page');
      if (screen.height < 500) {
        await tester.drag(find.byType(PrintedPages), const Offset(0, -250));
        await settle();
      }
      await tester.tap(find.byType(DiagramFrame).first);
      await settle();
      await _save(tester, '$prefix-board');
      if (screen == Screens.tablet) {
        await open('/books/document/${await add(_makeScannedBook)}');
        await _save(tester, '$prefix-djvu');
      }
      await open('/books/document/$text?page=2');
      await _save(tester, '$prefix-text');
      if (screen.width > 1000) {
        await tester.tap(find.byType(DiagramFrame).first);
        await settle();
        await _save(tester, '$prefix-text-board');
      }
      await open('/books/document/$text?page=3');
      await _save(tester, '$prefix-text-more');
      await open('/books/diagrams');
      await _save(tester, '$prefix-diagrams');
      await tester.tap(find.byIcon(Icons.tune));
      await settle();
      await _save(tester, '$prefix-filter');
      await tester.tap(find.text('Set up the pieces'));
      await settle();
      await tester.tap(find.text('As on the board'));
      await settle();
      await _save(tester, '$prefix-pieces');
      await tester.tap(find.widgetWithText(FilledButton, 'Search diagrams'));
      await settle();
      await tester.tap(find.byWidgetPredicate((it) => it is FilledButton).last);
      await settle();
      await tester.tap(find.byTooltip('Remove this filter'));
      await tester.pump();
      await tester.tap(find.text('Choose diagrams'));
      await tester.pump();
      await tester.tap(find.byType(MiniBoard).first);
      await settle();
      await _save(tester, '$prefix-chosen');
      await open('/books');
      debugDefaultTargetPlatformOverride = null;
      debugDisableShadows = true;
    });
  }
}

Future<void> _save(WidgetTester tester, String name) => tester.runAsync(() async {
  final screen = tester.binding.renderViews.single;
  final image = await (screen.debugLayer! as OffsetLayer).toImage(screen.paintBounds);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  File('build/screenshots/$name.png')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
});
