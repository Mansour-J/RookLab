import 'dart:io' show FileSystemException;

import 'package:dartchess/dartchess.dart' show Position, Side;
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/editor_board.dart';
import 'package:rooklab/documents/diagrams.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/text_document.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_header.dart';
import 'package:rooklab/features/books/book_settings.dart';
import 'package:rooklab/features/books/diagram_frame.dart';
import 'package:rooklab/features/books/diagram_panel.dart';
import 'package:rooklab/features/books/document_tile.dart';
import 'package:rooklab/features/books/printed_page.dart';
import 'package:rooklab/features/books/printed_pages.dart';
import 'package:rooklab/features/books/text_pages.dart';
import 'package:rooklab/storage/backup.dart';

import '../support/app.dart';
import '../support/epub_books.dart';
import '../support/fake_book.dart';
import '../support/pictures.dart';

const _opposition = '8/8/4k3/8/4PK2/8/8/8 w - - 0 1';
const _rooks = '1K1k4/1P6/8/8/8/8/r7/2R5 w - - 0 1';

extension on WidgetTester {
  /// The titles on the shelf, from the top.
  List<String> get titles => [
    for (final text in widgetList<Text>(find.byType(Text)))
      if (text.data case final title? when title.startsWith('Book ')) title,
  ];

  /// How wide a page is on the screen.
  double get pageWidth => getSize(find.byType(PrintedPage).first).width;

  Position get onBoard => container().read(boardControllerProvider).game.position;
}

Future<FakeLibrary> _start(
  WidgetTester tester,
  Map<String, AnyFakeBook> books, {
  Size screen = Screens.phone,
}) async {
  final library = FakeLibrary(books);
  await tester.startApp(onBoard: false, screen: screen, overrides: library.overrides);
  await tester.openScreen('Books');
  return library;
}

/// Opens a book that the user has just added.
Future<FakeLibrary> _open(
  WidgetTester tester,
  AnyFakeBook book, {
  Size screen = Screens.phone,
}) async {
  final library = await _start(tester, {
    book is FakeBook ? 'book.pdf' : 'book.epub': book,
  }, screen: screen);
  if (book is FakeBook && book.hasPictures) {
    await tester.tap(find.text('Add a book'));
    await tester.waitForPictures(isMissing: () => find.byType(PrintedPage).evaluate().isEmpty);
  } else {
    await tester.tapAndSettle(find.text('Add a book'));
  }
  return library;
}

/// A book with two diagrams on its second page, and one on the third.
FakeBook _withDiagrams() => FakeBook(
  boards: {
    1: [printedBoard(_opposition, area: const Rect.fromLTWH(0.3, 0.1, 0.4, 0.27))],
    2: [
      printedBoard(_rooks, area: const Rect.fromLTWH(0.3, 0.1, 0.4, 0.27)),
      printedBoard(_opposition, area: const Rect.fromLTWH(0.3, 0.6, 0.4, 0.27), bottom: Side.black),
    ],
  },
);

Words _words(
  String text, {
  bool isBold = false,
  bool isItalic = false,
  bool isRaised = false,
  String? link,
  String? picture,
}) => (
  text: text,
  isBold: isBold,
  isItalic: isItalic,
  isRaised: isRaised,
  link: link,
  picture: picture,
);

/// A test that waits at the end, because the place in a book is saved a moment later.
void _test(
  String description,
  Future<void> Function(WidgetTester tester) body, {
  TestVariant<Object?> variant = const DefaultTestVariant(),
}) => testWidgets(description, variant: variant, (tester) async {
  await body(tester);
  await tester.pump(const Duration(seconds: 1));
});

void main() {
  group('the shelf', () {
    _test('has books with pages, the last one read at the top', (tester) async {
      await _start(tester, {
        for (final name in ['a', 'b', 'c']) '$name.pdf': FakeBook(title: 'Book $name'),
      });
      await tester.tapAndSettle(find.text('Add a book'));
      expect(tester.titles, ['Book c', 'Book b', 'Book a']);
      expect(find.text('PDF · 12 pages'), findsNWidgets(3));

      await tester.tapAndSettle(find.text('Book a'));
      expect(find.text('Page 1 of 12'), findsOneWidget);
      await tester.pressKey(LogicalKeyboardKey.pageDown);
      await tester.pump(const Duration(seconds: 1));
      await tester.tapAndSettle(find.byTooltip('Back to the books'));
      expect(tester.titles.first, 'Book a');
      expect(find.textContaining('PDF · Page'), findsOneWidget);

      await tester.tapAndSettle(find.byTooltip('More: Book b'));
      await tester.tapAndSettle(find.text('Keep at the top'));
      expect(tester.titles, ['Book b', 'Book a', 'Book c']);
      await tester.tapAndSettle(find.byTooltip('More: Book b'));
      await tester.tapAndSettle(find.text('No longer at the top'));
      expect(tester.titles.first, 'Book a');
    });

    _test('finds a book by its title, if there are many', (tester) async {
      await _start(tester, {
        for (final name in ['one', 'two', 'three', 'four', 'five'])
          '$name.pdf': FakeBook(title: 'Book $name'),
      });
      await tester.tapAndSettle(find.text('Add a book'));
      await tester.enterText(find.widgetWithText(TextField, 'Search your books'), 'F book');
      await tester.pumpAndSettle();
      expect(tester.titles, ['Book five', 'Book four']);
      await tester.enterText(find.widgetWithText(TextField, 'Search your books'), 'six');
      await tester.pumpAndSettle();
      expect(tester.titles, isEmpty);
    });

    _test('renames a book, and brings one back that was removed', (tester) async {
      final library = await _open(tester, _withDiagrams());
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.byTooltip('Back to the books'));
      await tester.tapAndSettle(find.byTooltip('More: Endings for everyone'));
      await tester.tapAndSettle(find.text('Rename'));
      await tester.enterText(find.byType(EditableText), 'Book of endings');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(tester.titles, ['Book of endings']);

      await tester.tapAndSettle(find.byTooltip('More: Book of endings'));
      await tester.tapAndSettle(find.text('Remove'));
      expect(tester.titles, isEmpty);
      expect(database.select('SELECT * FROM diagrams'), isEmpty);
      await tester.tapAndSettle(find.text('Undo'));
      expect(tester.titles, ['Book of endings']);
      expect(database.select('SELECT * FROM diagrams'), hasLength(3));

      // The file goes when the app is started again, and the user cannot change their mind any more.
      await tester.tapAndSettle(find.byTooltip('More: Book of endings'));
      await tester.tapAndSettle(find.text('Remove'));
      expect(library.files.files, hasLength(1));
      await tester.startApp(onBoard: false, overrides: library.overrides);
      await tester.openScreen('Books');
      expect(library.files.files, isEmpty);
    });

    _test('says why a file cannot be read', (tester) async {
      final library = await _start(tester, {'book.pdf': FakeBook(title: 'Book')});
      for (final (problem, message) in [
        (DocumentProblem.damaged, 'This file is damaged'),
        (DocumentProblem.hasPassword, 'protected with a password'),
        (DocumentProblem.isLocked, 'The shop has locked this book'),
      ]) {
        library.problems['book.pdf'] = problem;
        await tester.tapAndSettle(find.text('Add a book'));
        expect(find.textContaining(message), findsOneWidget);
        expect(library.files.files, isEmpty);
      }
      library.problems.clear();
      await tester.tapAndSettle(find.text('Add a book'));
      expect(find.text('Page 1 of 12'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back to the books'));
      await tester.tapAndSettle(find.text('Add a book'));
      expect(find.text('This book is on the shelf already'), findsOneWidget);
    });

    _test('asks for the file again if a backup brought only the notes', (tester) async {
      final library = await _open(tester, FakeBook(title: 'Book'));
      await tester.pressKey(LogicalKeyboardKey.end);
      await tester.pump(const Duration(seconds: 1));
      await tester.tapAndSettle(find.byTooltip('Back to the books'));
      library.files.files.clear();
      tester.container().read(restoredProvider.notifier).add();
      await tester.pumpAndSettle();
      expect(find.textContaining('The file is not here'), findsOneWidget);

      await tester.tapAndSettle(find.text('Book'));
      expect(find.textContaining('its file is not'), findsOneWidget);
      library.books['other.pdf'] = FakeBook(title: 'Book two');
      library.chosen = ['photo'];
      await tester.tapAndSettle(find.text('Choose the file'));
      // Any file with this name begins like a PDF here, but nobody can open it.
      expect(find.textContaining('This file is damaged'), findsOneWidget);
      library.chosen = ['letter.txt'];
      await tester.tapAndSettle(find.text('Choose the file'));
      expect(find.textContaining('This file is none of these'), findsOneWidget);
      library.chosen = [FakeLibrary.lost];
      await tester.tapAndSettle(find.text('Choose the file'));
      expect(find.text('The file could not be read.'), findsOneWidget);
      expect(tester.takeException(), isA<FileSystemException>());
      library.chosen = [];
      await tester.tapAndSettle(find.text('Choose the file'));
      library.chosen = ['other.pdf'];
      await tester.tapAndSettle(find.text('Choose the file'));
      expect(find.textContaining('This is another file'), findsOneWidget);
      expect(find.text('Book two'), findsOneWidget);

      await tester.tapAndSettle(find.byTooltip('Back to the books'));
      await tester.tapAndSettle(find.text('Book'));
      library.chosen = ['book.pdf'];
      await tester.tapAndSettle(find.text('Choose the file'));
      expect(find.text('Page 12 of 12'), findsOneWidget);
    });

    _test('says what is wrong with a file that can no longer be read', (tester) async {
      final library = await _open(tester, FakeBook(title: 'Book'));
      await tester.tapAndSettle(find.byTooltip('Back to the books'));
      library.problems['book.pdf'] = DocumentProblem.damaged;
      await tester.tapAndSettle(find.text('Book'));
      expect(find.textContaining('This file is damaged'), findsOneWidget);
      expect(find.text('Choose the file'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back to the books'));
      expect(find.text('Add a book'), findsOneWidget);
    });

    _test('a book that is gone says so', (tester) async {
      await _start(tester, const {});
      await tester.openAt('/books/document/nobody');
      expect(find.text('This book is no longer there.'), findsOneWidget);
    });
  });

  group('reading', () {
    _test('goes on where one stopped, also after a restart', (tester) async {
      final library = await _open(tester, FakeBook(title: 'Book'));
      await tester.drag(find.byType(PrintedPages), const Offset(0, -1500));
      await tester.pumpAndSettle();
      final place = find.textContaining(' of 12').evaluate().single.widget as Text;
      expect(place.data, isNot('Page 1 of 12'));
      // At once, before anything was saved by itself.
      await tester.startApp(onBoard: false, overrides: library.overrides);
      await tester.openScreen('Books');
      await tester.tapAndSettle(find.text('Book'));
      expect(find.text(place.data!), findsOneWidget);
    });

    _test('goes to a page and to a chapter', (tester) async {
      await _open(
        tester,
        FakeBook(
          length: 60,
          chapters: [
            (title: 'Preface', page: 1, depth: 0),
            (title: 'Kings', page: 7, depth: 0),
            (title: 'The opposition', page: 9, depth: 1),
            for (var page = 10; page <= 40; page++) (title: 'Lesson $page', page: page, depth: 2),
          ],
        ),
      );
      await tester.tapAndSettle(find.text('Page 1 of 60'));
      await tester.enterText(find.byType(EditableText), '38');
      await tester.tapAndSettle(find.text('Go'));
      expect(find.text('Page 38 of 60'), findsOneWidget);

      await tester.chooseFromMenu('Contents');
      expect(find.text('Lesson 38').hitTestable(), findsOneWidget);
      await tester.drag(find.text('Lesson 38'), const Offset(0, 3000));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('The opposition'));
      expect(find.text('Page 9 of 60'), findsOneWidget);

      await tester.tapAndSettle(find.text('Page 9 of 60'));
      await tester.enterText(find.byType(EditableText), '900');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Page 60 of 60'), findsOneWidget);
    });

    _test('has keys for everything', variant: windows, (tester) async {
      await _open(
        tester,
        FakeBook(chapters: [(title: 'Kings', page: 4, depth: 0)]),
        screen: Screens.desktop,
      );
      Future<void> press(LogicalKeyboardKey key, String page) async {
        await tester.pressKey(key);
        expect(find.text('$page of 12'), findsOneWidget, reason: key.keyLabel);
      }

      await press(LogicalKeyboardKey.arrowRight, 'Page 2');
      await press(LogicalKeyboardKey.arrowRight, 'Page 3');
      await press(LogicalKeyboardKey.arrowDown, 'Page 3');
      await press(LogicalKeyboardKey.arrowLeft, 'Page 3');
      await press(LogicalKeyboardKey.arrowLeft, 'Page 2');
      await press(LogicalKeyboardKey.arrowUp, 'Page 2');
      await press(LogicalKeyboardKey.end, 'Page 12');
      await press(LogicalKeyboardKey.home, 'Page 1');
      for (final key in [LogicalKeyboardKey.space, LogicalKeyboardKey.pageDown]) {
        await tester.pressKey(key);
      }
      expect(find.text('Page 1 of 12'), findsNothing);
      for (var i = 0; i < 2; i++) {
        await tester.pressKey(LogicalKeyboardKey.pageUp);
      }
      expect(find.text('Page 1 of 12'), findsOneWidget);
      await tester.pressKey(LogicalKeyboardKey.keyC);
      await tester.tapAndSettle(find.text('Kings'));
      expect(find.text('Page 4 of 12'), findsOneWidget);
      await tester.pressKey(LogicalKeyboardKey.keyG);
      await tester.tapAndSettle(find.text('Cancel'));
      await tester.pressKey(LogicalKeyboardKey.keyD);
      expect(tester.widget<PrintedPage>(find.byType(PrintedPage).first).isDark, isTrue);
      await tester.pressKey(LogicalKeyboardKey.f1);
      expect(find.text('Go to a page'), findsOneWidget);
    });

    _test('moves at once when the system asks to reduce motion', variant: windows, (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(
        disableAnimations: true,
      );
      addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
      for (final (book, page) in [
        (FakeBook(title: 'Book'), find.byType(PrintedPage)),
        (
          FakeTextBook([
            for (var page = 1; page <= 9; page++)
              [
                for (var i = 0; i < 20; i++) Paragraph([_words('Words of page $page')]),
              ],
          ], title: 'Book'),
          find.textContaining('Words of page 1'),
        ),
      ]) {
        await _open(tester, book, screen: Screens.desktop);
        final top = tester.getTopLeft(page.first).dy;
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pump();
        final now = tester.getTopLeft(page.first).dy;
        expect(now, lessThan(top - 20));
        await tester.pumpAndSettle();
        expect(tester.getTopLeft(page.first).dy, now);
      }
    });

    _test('gets larger with keys and with the wheel, and stays so', variant: windows, (
      tester,
    ) async {
      final library = await _open(tester, FakeBook(title: 'Book'), screen: Screens.desktop);
      final width = tester.pageWidth;
      await tester.pressKey(LogicalKeyboardKey.equal);
      expect(tester.pageWidth, closeTo(width * 1.2, 1));
      await tester.pressKey(LogicalKeyboardKey.minus);
      expect(tester.pageWidth, closeTo(width, 1));

      // What is below the mouse stays there.
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      final page = find.byKey(const ValueKey(2));
      final mouse = tester.getTopLeft(page) + const Offset(400, 300);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      final pointer = TestPointer(1, PointerDeviceKind.mouse)..hover(mouse);
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, -350)));
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      final ratio = tester.pageWidth / width;
      expect(ratio, closeTo(2.01, 0.02));
      final now = (mouse - tester.getTopLeft(page)) / ratio;
      expect(now.dx, closeTo(400, 1));
      expect(now.dy, closeTo(300, 1));

      // Without Ctrl it scrolls.
      await tester.sendEventToBinding(pointer.scroll(const Offset(0, 100)));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(page).dy, closeTo(mouse.dy - 300 * ratio - 100, 1));

      await tester.startApp(onBoard: false, screen: Screens.desktop, overrides: library.overrides);
      await tester.openScreen('Books');
      await tester.tapAndSettle(find.text('Book'));
      expect(tester.pageWidth, closeTo(width * ratio, 1));
    });

    _test('gets larger between two fingers, and with a double tap', (tester) async {
      await _open(tester, FakeBook());
      final width = tester.pageWidth;
      final middle = tester.getCenter(find.byType(PrintedPages));
      final left = await tester.startGesture(middle - const Offset(40, 0), pointer: 7);
      final right = await tester.startGesture(middle + const Offset(40, 0), pointer: 8);
      for (var i = 0; i < 4; i++) {
        await left.moveBy(const Offset(-20, 0));
        await right.moveBy(const Offset(20, 0));
        await tester.pump();
      }
      expect(tester.pageWidth, closeTo(width * 3, 2));
      await left.up();
      await right.up();
      await tester.pumpAndSettle();

      // In all directions at once.
      final page = find.byKey(const ValueKey(1));
      final before = tester.getTopLeft(page);
      await tester.timedDragFrom(
        middle,
        const Offset(-90, -120),
        const Duration(milliseconds: 600),
      );
      await tester.pumpAndSettle();
      final moved = tester.getTopLeft(page) - before;
      expect(moved.dx, lessThan(-50));
      expect(moved.dy, lessThan(-50));

      Future<void> doubleTap() async {
        await tester.tapAt(middle);
        await tester.pump(const Duration(milliseconds: 80));
        await tester.tapAt(middle);
        await tester.pumpAndSettle();
      }

      await doubleTap();
      expect(tester.pageWidth, closeTo(width, 1));
      final held = middle - tester.getTopLeft(page);
      await doubleTap();
      expect(tester.pageWidth, closeTo(width * 2.2, 1));
      // What was below the finger still is.
      final now = (middle - tester.getTopLeft(page)) / 2.2;
      expect(now.dx, closeTo(held.dx, 1));
      expect(now.dy, closeTo(held.dy, 1));
    });

    _test('gets larger on a touchpad', variant: windows, (tester) async {
      await _open(tester, FakeBook(), screen: Screens.desktop);
      final width = tester.pageWidth;
      final pad = TestPointer(5, PointerDeviceKind.trackpad);
      final middle = tester.getCenter(find.byType(PrintedPages));
      await tester.sendEventToBinding(pad.panZoomStart(middle));
      await tester.sendEventToBinding(pad.panZoomUpdate(middle, scale: 1.5));
      await tester.sendEventToBinding(pad.panZoomUpdate(middle, scale: 2));
      await tester.sendEventToBinding(pad.panZoomEnd());
      await tester.pumpAndSettle();
      expect(tester.pageWidth, closeTo(width * 2, 1));
    });

    _test('draws only what is in sight when a page is large', (tester) async {
      final book = FakeBook();
      await _open(tester, book, screen: Screens.desktop);
      // The first was for the shelf.
      book.drawn.removeAt(0);
      // Pages nearby are ready, and no others.
      expect({for (final it in book.drawn) it.page}, {1, 2});
      expect(book.drawn.map((it) => it.width), everyElement(1680));
    });
  });

  group('a page that is drawn', () {
    /// The colours of some places on the first page, from 0 to 1 in both directions.
    Future<List<Color>> coloursAt(WidgetTester tester, List<Offset> places) async {
      final page = find.descendant(
        of: find.byType(PrintedPage).first,
        matching: find.byType(RepaintBoundary),
      );
      return (await tester.runAsync(() async {
        final image = await captureImage(page.evaluate().first);
        final bytes = (await image.toByteData())!;
        final (width, height) = (image.width, image.height);
        image.dispose();
        return [
          for (final place in places)
            switch (((place.dy * height).floor() * width + (place.dx * width).floor()) * 4) {
              final at => Color.fromARGB(
                255,
                bytes.getUint8(at),
                bytes.getUint8(at + 1),
                bytes.getUint8(at + 2),
              ),
            },
        ];
      }))!;
    }

    _test(
      'is as sharp as the screen, and only what is in sight when it is large',
      variant: windows,
      (tester) async {
        final book = FakeBook(title: 'Book', hasPictures: true);
        await _open(tester, book, screen: Screens.desktop);
        await tester.waitForPictures();
        expect({for (final it in book.drawn.skip(1)) it.width}, {1680});
        expect(
          {for (final it in book.drawn.skip(1)) it.part},
          {(left: 0, top: 0, width: 1680, height: 2520)},
        );

        // Now the whole page would have more points than are good for a phone.
        book.drawn.clear();
        for (var i = 0; i < 4; i++) {
          await tester.pressKey(LogicalKeyboardKey.equal);
        }
        await tester.waitForPictures();
        final width = (tester.pageWidth * 2).round();
        final details = book.drawn.where((it) => it.width == width).toList();
        expect(details, isNotEmpty);
        final PagePart(:left, :top, width: across, :height) = details.last.part!;
        expect(across * height, lessThan(width * width * 1.5 / 2));
        final page = tester.getRect(find.byType(PrintedPage).first);
        final window = tester.getRect(find.byType(PrintedPages));
        final inSight = window.intersect(page).shift(-page.topLeft);
        expect(left / 2, lessThanOrEqualTo(inSight.left + 1));
        expect(top / 2, lessThanOrEqualTo(inSight.top + 1));
        expect((left + across) / 2, greaterThanOrEqualTo(inSight.right - 1));
        expect((top + height) / 2, greaterThanOrEqualTo(inSight.bottom - 1));

        // A little further, it is there already. Further down, another part is wanted.
        book.drawn.clear();
        await tester.drag(find.byType(PrintedPages), const Offset(0, -20));
        await tester.waitForPictures();
        expect(book.drawn, isEmpty);
        await tester.drag(find.byType(PrintedPages), const Offset(0, -700));
        await tester.waitForPictures();
        expect(book.drawn.last.part!.top, greaterThan(top));

        // When it is small again, it is drawn as a whole.
        book.drawn.clear();
        for (var i = 0; i < 4; i++) {
          await tester.pressKey(LogicalKeyboardKey.minus);
        }
        await tester.waitForPictures();
        expect(book.drawn.last.part!.width, book.drawn.last.width);

        // The shelf has a small picture of the first page.
        await tester.tapAndSettle(find.byTooltip('Back to the books'));
        await tester.waitForPictures();
        expect(
          find.byWidgetPredicate((it) => it is Image && it.image is MemoryImage),
          findsOneWidget,
        );
      },
    );

    _test('can be dark, but its diagrams stay as they are', variant: windows, (tester) async {
      await _open(
        tester,
        FakeBook(
          hasPictures: true,
          boards: {
            1: [printedBoard(_rooks, area: const Rect.fromLTWH(0.3, 0.1, 0.4, 0.27))],
          },
        ),
        screen: Screens.desktop,
      );
      await tester.waitForPictures();
      const paper = Offset(0.1, 0.5), diagram = Offset(0.5, 0.2);
      expect(await coloursAt(tester, [paper, diagram]), everyElement(const Color(0xFFFFFFFF)));
      await tester.container().read(darkPagesProvider.notifier).select(true);
      await tester.pumpAndSettle();
      final [dark, light] = await coloursAt(tester, [paper, diagram]);
      expect(dark, PrintedPage.darkPaper);
      expect(light, const Color(0xFFFFFFFF));
    });
  });

  group('diagrams', () {
    _test('are found while one reads, those in sight first, and only once', (tester) async {
      final book = _withDiagrams();
      final library = await _open(tester, book);
      expect(book.searched, [for (var page = 1; page <= 12; page++) page]);
      expect(find.byType(DiagramFrame), findsWidgets);
      await tester.startApp(onBoard: false, overrides: library.overrides);
      await tester.openAt('/books/document/${FakeLibrary.idOf('book.pdf')}?page=2');
      expect(book.searched, hasLength(12));
      expect(find.byType(DiagramFrame), findsWidgets);
    });

    _test('are not looked for while that is paused', (tester) async {
      final book = _withDiagrams();
      final library = await _start(tester, {'book.pdf': book});
      await tester.container().read(findsDiagramsProvider.notifier).select(false);
      await tester.tapAndSettle(find.text('Add a book'));
      expect(book.searched, isEmpty);
      await tester.pressKey(LogicalKeyboardKey.end);
      await tester.tapAndSettle(find.byTooltip('More'));
      await tester.tapAndSettle(find.text('Look for diagrams'));
      // The last page is in sight, and what comes after it in the book is nothing.
      expect(book.searched.take(3), [11, 12, 10]);
      expect(book.searched, hasLength(12));
      expect(library.files.files, hasLength(1));
    });

    _test('open on a board beside the page, and go on there', variant: windows, (tester) async {
      await _open(tester, _withDiagrams(), screen: Screens.desktop);
      await tester.tapAndSettle(find.byType(DiagramFrame).first);
      expect(find.text('Page 1, diagram 1'), findsOneWidget);
      expect(tester.onBoard.fen, _opposition);
      // The page is still there, and the keys of the page work.
      expect(find.byType(PrintedPages).hitTestable(), findsOneWidget);
      await tester.tapMoves(['f4e3', 'e6e5']);

      await tester.tapAndSettle(find.byTooltip('Next diagram'));
      expect(find.text('Page 2, diagram 1'), findsOneWidget);
      expect(tester.onBoard.fen, _rooks);
      await tester.tapAndSettle(find.byTooltip('Next diagram'));
      expect(tester.orientation, Side.black);
      await tester.tapAndSettle(find.byTooltip('Previous diagram'));
      await tester.tapAndSettle(find.byTooltip('Previous diagram'));
      // With the moves that the user has played.
      expect(tester.container().read(boardControllerProvider).game.moves, hasLength(2));
      await tester.tapAndSettle(find.byTooltip(RegExp('^More: Page')));
      await tester.tapAndSettle(find.text('Back to the diagram'));
      expect(tester.onBoard.fen, _opposition);

      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(find.text('Page 1, diagram 1'), findsNothing);
    });

    _test('open in front of the page on a phone, with a way back', (tester) async {
      await _open(tester, _withDiagrams());
      await tester.tapAndSettle(find.byType(DiagramFrame).first);
      expect(find.byType(PrintedPages).hitTestable(), findsNothing);
      await tester.tapAndSettle(find.byTooltip('Close'));
      expect(find.byType(PrintedPages).hitTestable(), findsOneWidget);

      await tester.tapAndSettle(find.byType(DiagramFrame).first);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(PrintedPages).hitTestable(), findsOneWidget);

      await tester.tapAndSettle(find.byType(DiagramFrame).first);
      await tester.tapAndSettle(find.byTooltip(RegExp('^More: Page')));
      await tester.tapAndSettle(find.text('Show it in the book'));
      expect(find.byType(PrintedPages).hitTestable(), findsOneWidget);
    });

    _test('no words above a board beside a page are shortened', (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final books = {
        for (final (index, fen) in [
          _opposition,
          // White has more of everything.
          'rn2k3/8/8/8/8/8/PP6/RNBQK2R w - - 0 1',
        ].indexed)
          'book$index.pdf': FakeBook(
            title: 'Book $index',
            boards: {
              1: [printedBoard(fen, area: const Rect.fromLTWH(0.3, 0.1, 0.4, 0.27))],
            },
          ),
      };
      for (final screen in [Screens.tablet, Screens.phoneSideways, Screens.smallPhone]) {
        for (final textSize in [1.0, 1.3, 2.0]) {
          tester.platformDispatcher.textScaleFactorTestValue = textSize;
          for (final MapEntry(key: name, value: book) in books.entries) {
            await _start(tester, {name: book}, screen: screen);
            await tester.tapAndSettle(find.text('Add a book'));
            final id = FakeLibrary.idOf(name);
            await tester.openAt(documentLocation(id, page: 1, diagram: 1));
            final header = find.byType(BoardHeader);
            expect(header, findsOneWidget, reason: '$name, $screen, $textSize');
            final lines = tester.renderObjectList<RenderParagraph>(
              find.descendant(of: find.byType(DiagramPanel), matching: find.byType(RichText)),
            );
            expect(
              [
                for (final line in lines)
                  if (line.didExceedMaxLines) line.text.toPlainText(),
              ],
              isEmpty,
              reason: '$name, $screen, $textSize',
            );
            if (screen == Screens.tablet && textSize == 1) {
              expect(tester.getSize(find.text('White to move')).height, lessThan(30));
            }
          }
        }
      }
    });

    _test('the board gets another size with the handle', (tester) async {
      await _open(tester, _withDiagrams(), screen: Screens.tabletSideways);
      await tester.tapAndSettle(find.byType(DiagramFrame).first);
      final handle = find.byWidgetPredicate(
        (it) => it is Semantics && it.properties.label == 'Size of the board',
      );
      final before = tester.getCenter(handle).dx;
      await tester.drag(handle, const Offset(100, 0));
      await tester.pumpAndSettle();
      expect(tester.getCenter(handle).dx, greaterThan(before + 60));

      // Screen readers have no drag, but can make it larger and smaller.
      final semantics = tester.ensureSemantics();
      final slider = find.semantics.byLabel('Size of the board');
      final dragged = tester.getCenter(handle).dx;
      tester.semantics.increase(slider);
      await tester.pumpAndSettle();
      expect(tester.getCenter(handle).dx, lessThan(dragged - 50));
      tester.semantics.decrease(slider);
      await tester.pumpAndSettle();
      expect(tester.getCenter(handle).dx, closeTo(dragged, 2));
      semantics.dispose();
      await tester.openAt('/books');
      await tester.tapAndSettle(find.text('Endings for everyone'));
      await tester.tapAndSettle(find.byType(DiagramFrame).first);
      expect(tester.getCenter(handle).dx, greaterThan(before + 60));
    });

    _test('can be corrected, which newer eyes do not change', (tester) async {
      final book = FakeBook(
        // The king of White was not recognised.
        boards: {
          1: [printedBoard('8/8/4k3/8/4P3/8/8/8 w - - 0 1', certainty: 0.3)],
        },
      );
      final library = await _open(tester, book);
      expect(find.byIcon(Icons.question_mark), findsOneWidget);
      await tester.tapAndSettle(find.byType(DiagramFrame));
      expect(find.textContaining('not possible in chess'), findsOneWidget);
      await tester.tapAndWait(find.text('Correct the position'));
      await tester.tapAndSettle(find.bySemanticsLabel('White king'));
      final board = tester.getRect(find.byType(EditorBoard));
      // On f4.
      await tester.tapAt(board.topLeft + const Offset(5.5, 4.5) * (board.width / 8));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Use this position'));
      await tester.tapAndSettle(find.text('Use this position'));
      expect(tester.onBoard.fen, _opposition);

      database.execute('DELETE FROM document_pages');
      await tester.startApp(onBoard: false, overrides: library.overrides);
      await tester.openAt('/books/document/${FakeLibrary.idOf('book.pdf')}');
      expect(book.searched.where((page) => page == 1), hasLength(greaterThan(1)));
      expect(database.select('SELECT fen FROM diagrams').single['fen'], _opposition);
      expect(find.byIcon(Icons.question_mark), findsNothing);
    });

    _test('can be Black\'s turn, or no diagram at all', (tester) async {
      await _open(tester, _withDiagrams());
      await tester.tapAndSettle(find.byType(DiagramFrame).first);
      Future<void> choose(String action) async {
        await tester.tapAndSettle(find.byTooltip(RegExp('^More: Page')));
        await tester.tapAndSettle(find.text(action).last);
      }

      await choose('Black to move');
      expect(tester.onBoard.turn, Side.black);
      await choose('White to move');
      expect(tester.onBoard.fen, _opposition);

      final frames = find.byType(DiagramFrame).evaluate().length;
      await choose('This is no diagram');
      expect(find.byType(DiagramFrame), findsNWidgets(frames - 1));
      await tester.tapAndSettle(find.text('Undo'));
      expect(find.byType(DiagramFrame), findsNWidgets(frames));
    });

    _test('have notes that save themselves', (tester) async {
      await _open(tester, _withDiagrams());
      await tester.tapAndSettle(find.byType(DiagramFrame).first);
      await tester.tapAndSettle(find.text('Add a note'));
      await tester.enterText(find.byType(EditableText).last, 'The pawn must wait.');
      expect(database.select('SELECT note FROM diagrams').first['note'], 'The pawn must wait.');
      await tester.tapAndSettle(find.text('Close'));
      expect(find.text('The pawn must wait.'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Close'));
      expect(find.byIcon(Icons.edit_note), findsOneWidget);
      await tester.tapAndSettle(find.byType(DiagramFrame).first);
      await tester.tapAndSettle(find.text('The pawn must wait.'));
      await tester.enterText(find.byType(EditableText).last, ' ');
      await tester.tapAndSettle(find.text('Close'));
      expect(find.text('Add a note'), findsOneWidget);
    });

    _test('an error of the eyes stops nothing', (tester) async {
      final book = _withDiagrams();
      final library = FakeLibrary({'book.pdf': book});
      await tester.startApp(
        onBoard: false,
        overrides: [
          ...library.overrides.take(3),
          findBoardsOf((picture) async {
            if (picture.pixels[0] == 1) throw StateError('Blind');
            return book.find(picture);
          }),
        ],
      );
      await tester.openScreen('Books');
      await tester.tapAndSettle(find.text('Add a book'));
      expect(tester.takeException(), isStateError);
      expect(book.searched, hasLength(11));
      // It is tried again another time.
      expect(database.select('SELECT page FROM document_pages WHERE page = 1'), isEmpty);
    });
  });

  group('a book whose text flows', () {
    FakeTextBook book() => FakeTextBook(
      [
        [
          Paragraph([_words('The opposition')], heading: 1),
          Paragraph([
            _words('Two kings '),
            _words('look', isBold: true),
            _words(' at '),
            _words('each other', isItalic: true),
            _words('. See '),
            _words('the last page', link: 'end'),
            _words('2', isRaised: true, link: 'end'),
            _words('3', isRaised: true),
            _words('K', picture: 'king.png'),
            _words('Q', picture: 'gone.png'),
          ]),
          Paragraph([_words('First')], indent: 1, marker: '1.'),
          const PictureBlock('board.png', description: 'White wins'),
          const PictureBlock('gone.png', description: 'A portrait'),
          const BoardBlock('8/8/4k3/8/4PK2/8/8/8'),
          const RuleBlock(),
          TableBlock([
            [
              [_words('Move')],
              [_words('Name')],
            ],
            [
              [_words('1. e4')],
            ],
          ]),
        ],
        for (var page = 2; page <= 30; page++)
          [
            for (var i = 0; i < 6; i++)
              Paragraph([_words('Page $page, paragraph $i. ${'The king walks. ' * 12}')]),
          ],
      ],
      links: const {'end': 30},
      chapters: const [(title: 'The opposition', page: 1, depth: 0)],
      pictures: {'board.png': makePng(200, 200), 'king.png': makePng(20, 20)},
      boards: const {'board.png': _rooks},
    );
    Finder onPage(String text) => find.textContaining(text, findRichText: true);

    _test('has its text, and leads to other pages', (tester) async {
      await _open(tester, book());
      expect(onPage('Two kings look at each other'), findsOneWidget);
      expect(tester.getSemantics(find.text('The opposition')), isSemantics(isHeader: true));
      await tester.tapOnText(find.textRange.ofSubstring('the last page'));
      await tester.pumpAndSettle();
      expect(find.text('Page 30 of 30'), findsOneWidget);
      expect(onPage('Page 30, paragraph 0').hitTestable(), findsOneWidget);
      await tester.chooseFromMenu('Contents');
      await tester.tapAndSettle(find.text('The opposition').last);
      await tester.tapAndSettle(find.text('2'));
      expect(find.text('Page 30 of 30'), findsOneWidget);
    });

    _test('goes on at the same words, also when they get larger', (tester) async {
      final library = await _open(tester, book());
      for (var i = 0; i < 4; i++) {
        await tester.drag(find.byType(TextPages), const Offset(0, -700));
        await tester.pumpAndSettle();
      }
      String top() {
        final paragraphs = [
          for (final element in onPage('paragraph').evaluate())
            if (element.widget is RichText)
              (
                box: element.renderObject! as RenderBox,
                text: (element.widget as RichText).text.toPlainText().substring(0, 20),
              ),
        ];
        final edge = tester.getTopLeft(find.byType(TextPages)).dy;
        double topOf(RenderBox box) => box.localToGlobal(Offset.zero).dy;
        return paragraphs
            .where(
              (it) => topOf(it.box) <= edge + 12 && topOf(it.box) + it.box.size.height > edge - 12,
            )
            .last
            .text;
      }

      final before = top();
      final size = tester.getSize(onPage(before)).height;
      await tester.chooseFromMenu('Larger');
      expect(tester.getSize(onPage(before)).height, greaterThan(size));
      expect(top(), before);
      await tester.startApp(onBoard: false, overrides: library.overrides);
      await tester.openScreen('Books');
      expect(find.textContaining('ePub · Page'), findsOneWidget);
      await tester.tapAndSettle(find.text('Openings in plain words'));
      expect(top(), before);
      await tester.tapAndSettle(find.byTooltip('More'));
      expect(find.text('Smaller'), findsOneWidget);
      expect(find.text('Dark pages'), findsNothing);
    });

    _test('gets larger with the wheel and with fingers', (tester) async {
      await _open(tester, book());
      BookTextSize size() => tester.container().read(bookTextSizeProvider);
      final middle = tester.getCenter(find.byType(TextPages));
      final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(middle);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      for (var i = 0; i < 2; i++) {
        await tester.sendEventToBinding(mouse.scroll(const Offset(0, -30)));
      }
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(size(), BookTextSize.large);

      final left = await tester.startGesture(middle - const Offset(40, 0), pointer: 7);
      final right = await tester.startGesture(middle + const Offset(40, 0), pointer: 8);
      await left.moveBy(const Offset(-15, 0));
      await right.moveBy(const Offset(15, 0));
      await tester.pumpAndSettle();
      expect(size(), BookTextSize.veryLarge);
      // There is nothing larger than that.
      await right.moveBy(const Offset(60, 0));
      await tester.pumpAndSettle();
      expect(size(), BookTextSize.veryLarge);
      await left.up();
      await right.up();

      final pad = TestPointer(5, PointerDeviceKind.trackpad);
      await tester.sendEventToBinding(pad.panZoomStart(middle));
      await tester.sendEventToBinding(pad.panZoomUpdate(middle, scale: 0.9));
      await tester.sendEventToBinding(pad.panZoomUpdate(middle, scale: 0.7));
      await tester.sendEventToBinding(pad.panZoomUpdate(middle, scale: 0.5));
      await tester.sendEventToBinding(pad.panZoomUpdate(middle, scale: 0.35));
      await tester.sendEventToBinding(pad.panZoomUpdate(middle, scale: 0.2));
      await tester.sendEventToBinding(pad.panZoomEnd());
      await tester.pumpAndSettle();
      expect(size(), BookTextSize.small);
    });

    _test('has keys to go through it', variant: windows, (tester) async {
      await _open(tester, book(), screen: Screens.desktop);
      await tester.pressKey(LogicalKeyboardKey.end);
      expect(find.text('Page 30 of 30'), findsOneWidget);
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(find.text('Page 29 of 30'), findsOneWidget);
      await tester.pressKey(LogicalKeyboardKey.home);
      await tester.pressKey(LogicalKeyboardKey.pageDown);
      await tester.pressKey(LogicalKeyboardKey.pageDown);
      expect(find.text('Page 1 of 30'), findsNothing);
      await tester.pressKey(LogicalKeyboardKey.pageUp);
      await tester.pressKey(LogicalKeyboardKey.pageUp);
      await tester.pressKey(LogicalKeyboardKey.pageUp);
      expect(find.text('Page 1 of 30'), findsOneWidget);
    });

    _test('opens its diagrams beside the text', variant: windows, (tester) async {
      await _open(tester, book(), screen: Screens.desktop);
      expect(find.byType(DiagramFrame), findsNWidgets(2));
      await tester.tapAndSettle(find.byType(DiagramFrame).first);
      expect(tester.onBoard.fen, _rooks);
      await tester.tapAndSettle(find.byTooltip(RegExp('^More: Page')));
      expect(find.text('Correct the position'), findsOneWidget);
      await tester.pressKey(LogicalKeyboardKey.escape);

      // The next one is in letters, so it is as the book has it. And it comes into sight.
      await tester.tapAndSettle(find.byTooltip('Next diagram'));
      expect(tester.onBoard.fen, _opposition);
      expect(find.byType(DiagramFrame).last.hitTestable(), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip(RegExp('^More: Page')));
      expect(find.text('Correct the position'), findsNothing);
      await tester.pressKey(LogicalKeyboardKey.escape);
      await tester.pressKey(LogicalKeyboardKey.end);
      await tester.tapAndSettle(find.byTooltip('Previous diagram'));
      expect(find.byType(DiagramFrame).first.hitTestable(), findsOneWidget);
    });
  });
}
