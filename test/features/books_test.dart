import 'dart:async';
import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/documents/document_files.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/small_file.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/books/book_text.dart';
import 'package:rooklab/features/books/book_view.dart';
import 'package:rooklab/features/books/free_books.dart';
import 'package:rooklab/features/books/reader_controller.dart';
import 'package:rooklab/storage/files.dart';

import '../support/app.dart';
import '../support/books.dart';
import '../support/every_screen.dart' show platformOf;
import '../support/fake_book.dart';

/// A paragraph in one line, with a star for each step to the right.
List<String> _written(List<BookParagraph> paragraphs) => [
  for (final BookParagraph(:parts, :depth) in paragraphs)
    [
      '*' * depth,
      for (final part in parts)
        switch (part) {
          BookWords(:final text) => '"$text"',
          BookMove(:final node, :final hasNumber) => hasNumber ? node.numbered : node.san,
        },
    ].where((it) => it.isNotEmpty).join(' '),
];

extension on WidgetTester {
  Future<String> addBook([String pgn = bookPgn, String name = 'My_book.pgn']) async {
    final id = await container().read(bookShelfProvider.notifier).add((
      name: name,
      bytes: utf8.encode(pgn),
    ));
    await pumpAndSettle();
    return id!;
  }

  ReaderState reader(String id, [int number = 1]) =>
      container().read(readerProvider((book: id, number: number)))!;

  String line(String id, [int number = 1]) =>
      reader(id, number).game.moves.map((move) => move.san).join(' ');

  /// Whether the current move can be seen, as far as the text goes.
  Offset boardPoint(double x) {
    final board = getRect(find.byWidgetPredicate((it) => '${it.runtimeType}' == 'Chessboard'));
    return Offset(board.left + board.width * x, board.center.dy);
  }
}

void main() {
  group('the text of a game', () {
    test('puts comments and variations where they belong', () {
      final game = readBookGame(
        '{Hello} 1. e4 {King} e5 2. Nf3 (2. f4 {brave} exf4 (2... d5 3. exd5)) (2. Nc3) 2... Nc6 *',
      ).game;
      expect(_written(bookParagraphs(game.start)), [
        '"Hello"',
        '1. e4',
        '"King"',
        '1… e5 2. Nf3',
        '* 2. f4 "brave" 2… exf4',
        '** 2… d5 3. exd5',
        '* 2. Nc3',
        '2… Nc6',
      ]);
    });

    test('does not give away the next move to somebody who guesses', () {
      final game = readBookGame('1. e4 {a} e5 (1... c5 {b}) 2. Nf3 {c} *').game;
      expect(_written(bookParagraphsSoFar(game)), isEmpty);
      expect(_written(bookParagraphsSoFar(game.forward().forward())), [
        '1. e4',
        '"a"',
        '1… e5',
        '* 1… c5 "b"',
      ]);
    });

    test('leaves out what only means something to a program', () {
      final game = readBookGame(
        '{[#] Look @@StartBracket@@here@@EndBracket@@ [%evp 0,1,2] @@StartFEN@@8/8@@EndFEN@@} 1. e4 *',
      ).game;
      expect(game.start.words, 'Look (here)');
    });

    test('keeps the order of reading, and paragraphs short', () {
      final moves = [for (var i = 1; i <= 60; i++) i.isOdd ? '$i. Nf3 Nf6' : '$i. Ng1 Ng8']
          .join(' ');
      final game = readBookGame('$moves *').game;
      expect(movesInReadingOrder(game.start), game.toEnd().moves);
      expect(bookParagraphs(game.start).length, 5);
    });
  });

  testWidgets('has a space between words and moves', (tester) async {
    await tester.startApp(onBoard: false);
    final id = await tester.addBook('1. e4 (1. d4 {is good.} d5) e5 *');
    await tester.openAt('/books/$id/1');
    expect(find.textContaining('d4 is good. 1… d5', findRichText: true), findsOneWidget);
  });

  group('a free book', () {
    const title = 'Chess Fundamentals';

    testWidgets('is downloaded, opened, and no longer offered', (tester) async {
      final asked = <Uri>[];
      await tester.startApp(
        onBoard: false,
        overrides: [
          getSmallFileProvider.overrideWithValue((
            address, {
            required bytes,
            required sha256Sum,
          }) async {
            asked.add(address);
            return utf8.encode(bookPgn);
          }),
        ],
      );
      await tester.openScreen('Books');
      expect(find.text('Get'), findsNWidgets(FreeBook.values.length));
      await tester.tapAndSettle(find.text('Get').first);
      expect(asked, [FreeBook.chessFundamentals.address]);
      expect(tester.container().read(bookShelfProvider).single.title, title);
      expect(find.text('About pawns'), findsOneWidget);

      await tester.openAt('/books');
      expect(find.text(title), findsOneWidget);
      expect(find.text('Get'), findsNWidgets(FreeBook.values.length - 1));
    });

    testWidgets('says why it cannot be had', (tester) async {
      await tester.startApp(
        onBoard: false,
        overrides: [
          getSmallFileProvider.overrideWithValue(
            (address, {required bytes, required sha256Sum}) async =>
                throw const DownloadException(DownloadProblem.notConnected),
          ),
        ],
      );
      await tester.openScreen('Books');
      await tester.tapAndSettle(find.text('Get').first);
      expect(find.textContaining('The internet cannot be reached'), findsOneWidget);
      expect(tester.container().read(bookShelfProvider), isEmpty);
      expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton).first).enabled, isTrue);
    });
  });

  testWidgets('a book that cannot be added says so, and another can be tried', (tester) async {
    final arriving = Completer<Uint8List>();
    await tester.startApp(
      onBoard: false,
      overrides: [
        chooseBooksProvider.overrideWithValue(() async => throw StateError('No access')),
        getSmallFileProvider.overrideWithValue(
          (address, {required bytes, required sha256Sum}) => arriving.future,
        ),
      ],
    );
    await tester.openScreen('Books');
    final add = find.text('Add a book');
    await tester.tapAndSettle(add);
    expect(tester.takeException(), isStateError);
    expect(find.text('The file could not be read.'), findsOneWidget);

    await tester.tap(find.text('Get').first);
    await tester.pump();
    // One at a time.
    expect(find.bySemanticsLabel('Adding the book…'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton).first).enabled, isFalse);
    arriving.completeError(StateError('No room'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isStateError);
    expect(find.text('The file could not be saved. Try again.'), findsOneWidget);
    expect(find.bySemanticsLabel('Adding the book…'), findsNothing);
    expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton).first).enabled, isTrue);
  });

  testWidgets('says that books are not kept if there is nowhere to keep them', (tester) async {
    await tester.startApp(
      onBoard: false,
      openGames: () async => throw StateError('From a newer version'),
    );
    expect(tester.takeException(), isStateError);
    await tester.openScreen('Books');
    expect(find.textContaining('is gone when you close it'), findsOneWidget);
  });

  test('a file without games is no book', () {
    expect(splitBook(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0, 16, 74, 70])), isEmpty);
    expect(splitBook(utf8.encode('Dear diary, today I lost.')), isEmpty);
    expect(splitBook(utf8.encode('1. e4 e5 *')), hasLength(1));
    expect(splitBook(utf8.encode(bookPgn)).map((it) => it.white), [
      'Greco, Gioachino',
      'About pawns',
      'White to play and mate',
      null,
    ]);
  });

  test('a file is taken apart away from the screen, with the same result', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final bytes = utf8.encode(bookPgn);
    expect(await container.read(splitBookProvider)(bytes), splitBook(bytes));
  });

  test('names a book after its file', () {
    expect(titleOf('My_first__book.PGN'), 'My first book');
    expect(titleOf('.pgn'), 'PGN');
  });

  testWidgets('adds a book from a file, and does not add it twice', (tester) async {
    ChosenBook file(String name, List<int> bytes) => (name: name, open: () => Stream.value(bytes));
    final files = [file('Greco.pgn', utf8.encode(bookPgn))];
    await tester.startApp(
      onBoard: false,
      overrides: [
        chooseBooksProvider.overrideWithValue(() async => files),
        documentFilesProvider.overrideWithValue(FakeDocumentFiles()),
      ],
    );
    await tester.openScreen('Books');
    await tester.tapAndSettle(find.text('Add a book'));
    expect(find.text('Greco'), findsOneWidget);
    expect(find.text('Start reading'), findsOneWidget);

    await tester.tapAndSettle(find.byTooltip('Back to the books'));
    await tester.tapAndSettle(find.text('Add a book'));
    expect(find.text('This book is on the shelf already'), findsOneWidget);
    expect(tester.container().read(bookShelfProvider), hasLength(1));

    files[0] = file('photo.jpg', [1, 2, 3]);
    await tester.tapAndSettle(find.byTooltip('Back to the books'));
    await tester.tapAndSettle(find.text('Add a book'));
    expect(find.textContaining('there are no games in it'), findsOneWidget);
  });

  testWidgets('says once how to turn the pages', (tester) async {
    final hint = find.textContaining('Tap the right half of the board');
    await tester.startApp(onBoard: false);
    final id = await tester.addBook();
    await tester.openAt('/books/$id/1');
    expect(hint, findsOneWidget);
    // It is not in front of the moves to choose from.
    await tester.pressKey(LogicalKeyboardKey.arrowRight);
    await tester.pressKey(LogicalKeyboardKey.arrowRight);
    expect(hint, findsNothing);
    expect(find.widgetWithText(ActionChip, 'f4!?'), findsOneWidget);
    await tester.pressKey(LogicalKeyboardKey.home);
    await tester.tapAndSettle(find.text('Got it'));
    expect(hint, findsNothing);

    storePreferences({});
    await tester.startApp(onBoard: false);
    await tester.openAt('/books/$id/2');
    await tester.openAt('/books/$id/1');
    await tester.pressKey(LogicalKeyboardKey.home);
    expect(hint, findsOneWidget);
    // Whoever turns one knows it.
    await tester.tapAt(tester.boardPoint(0.8));
    await tester.pumpAndSettle();
    await tester.pressKey(LogicalKeyboardKey.home);
    expect(hint, findsNothing);
    // The place is saved a moment later.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('goes from game to game next to its number, and through the moves below', (
    tester,
  ) async {
    await tester.startApp(onBoard: false);
    final id = await tester.addBook();
    await tester.openAt('/books/$id/1');
    expect(
      tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.skip_previous)).onPressed,
      isNull,
    );
    expect(
      tester.getCenter(find.byTooltip('Next game')).dy,
      closeTo(tester.getCenter(find.text('1 of 4')).dy, 30),
    );
    await tester.tapAndSettle(find.byTooltip('Next game'));
    expect(find.text('2 of 4'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Previous game'));
    await tester.tapAndSettle(find.byTooltip('To the end'));
    expect(tester.line(id), endsWith('Kf8 Bg5'));
    // The star gives way on a narrow phone.
    tester.resizeTo(Screens.smallPhone);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Mark this game'), findsNothing);
    await tester.chooseFromMenu('Mark this game');
    await tester.openAt('/books/$id');
    await tester.tapAndSettle(find.text('Marked'));
    expect(find.textContaining('Greco'), findsOneWidget);
  });

  testWidgets('goes through the moves with the wheel of the mouse', variant: windows, (
    tester,
  ) async {
    await tester.startApp(onBoard: false, screen: Screens.desktop);
    final id = await tester.addBook();
    await tester.openAt('/books/$id/1');
    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(tester.boardPoint(0.5));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 40)));
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, 40)));
    await tester.pumpAndSettle();
    expect(tester.line(id), 'e4 e5');
    await tester.sendEventToBinding(mouse.scroll(const Offset(0, -40)));
    await tester.pumpAndSettle();
    expect(tester.line(id), 'e4');
    // The place is saved a moment later.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('reads a game with taps, swipes and keys', (tester) async {
    await tester.startApp(onBoard: false);
    final id = await tester.addBook();
    await tester.openAt('/books/$id/1');
    await tester.tapAt(tester.boardPoint(0.8));
    await tester.pumpAndSettle();
    await tester.tapAt(tester.boardPoint(0.8));
    await tester.pumpAndSettle();
    expect(tester.line(id), 'e4 e5');
    // The moves to choose from.
    await tester.tapAndSettle(find.widgetWithText(ActionChip, 'f4!?'));
    expect(tester.line(id), 'e4 e5 f4');
    await tester.tapAt(tester.boardPoint(0.2));
    await tester.pumpAndSettle();
    expect(tester.line(id), 'e4 e5');
    await tester.pressKey(LogicalKeyboardKey.end);
    expect(tester.line(id), endsWith('Kf8 Bg5'));
    await tester.longPressAt(tester.boardPoint(0.2));
    await tester.pumpAndSettle();
    expect(tester.line(id), '');

    await tester.flingFrom(tester.boardPoint(0.8), const Offset(-250, 0), 1000);
    await tester.pumpAndSettle();
    expect(find.textContaining('Pawns are the soul', findRichText: true), findsOneWidget);
    await tester.pressKey(LogicalKeyboardKey.pageDown);
    await tester.pressKey(LogicalKeyboardKey.pageDown);
    expect(find.textContaining('This game cannot be shown'), findsOneWidget);
    // There is no fifth game.
    await tester.pressKey(LogicalKeyboardKey.pageDown);
    expect(find.text('4 of 4'), findsOneWidget);
  });

  testWidgets('opens where the user left off, also after a restart', (tester) async {
    await tester.startApp(onBoard: false);
    final id = await tester.addBook();
    await tester.openAt('/books/$id/1');
    final controller = tester.container().read(readerProvider((book: id, number: 1)).notifier);
    controller
      ..forward()
      ..forward()
      ..goTo(tester.reader(id).game.current.children[1])
      ..forward();
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.byTooltip('Mark this game'));
    final line = tester.line(id);
    expect(line, 'e4 e5 Bc4 Nf6');

    await tester.startApp(onBoard: false);
    await tester.openAt('/books/$id');
    await tester.tapAndSettle(find.text('Continue with game 1'));
    expect(tester.line(id), line);
    await tester.tapAndSettle(find.byTooltip('Back to the contents'));
    await tester.tapAndSettle(find.text('Marked'));
    expect(find.textContaining('Greco'), findsOneWidget);
    expect(find.textContaining('About pawns'), findsNothing);
    await tester.tapAndSettle(find.text('Marked'));
    await tester.enterText(find.byType(EditableText), 'exercise MATE');
    await tester.pumpAndSettle();
    expect(find.textContaining('White to play'), findsOneWidget);
    expect(find.textContaining('Greco'), findsNothing);
  });

  testWidgets('keeps the place when the app is closed at once', (tester) async {
    await tester.startApp(onBoard: false);
    final id = await tester.addBook();
    await tester.openAt('/books/$id/1');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    String? stored() =>
        database.select('SELECT path FROM book_games WHERE number = 1').single['path'] as String?;
    expect(stored(), isNot('0'));
    await tester.startApp(onBoard: false);
    expect(stored(), '0');
  });

  testWidgets('has the way to each game, and those that were not read', (tester) async {
    await tester.startApp(onBoard: false, screen: Screens.desktop);
    final id = await tester.addBook();
    await tester.openScreen('Books');
    await tester.tapAndSettle(find.text('My book'));
    await tester.tapAndSettle(find.textContaining('About pawns'));
    expect(find.text('2 of 4'), findsOneWidget);
    await tester.pressKey(LogicalKeyboardKey.pageUp);
    expect(find.text('1 of 4'), findsOneWidget);
    await tester.pressKey(LogicalKeyboardKey.end);
    await tester.openAt('/books/$id');
    await tester.tapAndSettle(find.text('Not read'));
    expect(find.textContaining('Greco'), findsNothing);
    expect(find.textContaining('White to play'), findsOneWidget);
  });

  testWidgets('a game can be turned round and copied, and says what is missing', (tester) async {
    final clipboard = FakeClipboard(tester.binding.defaultBinaryMessenger);
    await tester.startApp(onBoard: false);
    final id = await tester.addBook('1. e4 (1. d4 Ke4) {King} 1... e5 *');
    await tester.openAt('/books/$id/1');
    expect(find.textContaining('1 variation has a move that is not legal'), findsOneWidget);
    expect(tester.reader(id).orientation, Side.white);
    await tester.chooseFromMenu('Flip board');
    expect(tester.orientation, Side.black);
    await tester.chooseFromMenu('Copy the game (PGN)');
    expect(find.text('The game was copied'), findsOneWidget);
    expect(clipboard.text, contains('1. e4'));
    expect(clipboard.text, contains('( 1. d4 )'));
  });

  testWidgets('the reading settings count at once, and are kept', (tester) async {
    await tester.startApp(onBoard: false, screen: Screens.desktop);
    final id = await tester.addBook('1. e4 (1. d4 d5) e5 *');
    await tester.openAt('/books/$id/1');
    double size() => tester.widget<BookView>(find.byType(BookView)).scale;
    final before = size();
    await tester.chooseFromMenu('Reading settings');
    await tester.tapAndSettle(find.text('Very large'));
    expect(size(), greaterThan(before));
    await tester.tapAndSettle(find.text('1'));
    await tester.tapAndSettle(find.byType(Switch));
    await tester.tapAndSettle(find.text('Black'));
    await tester.tapAndSettle(find.text('Close'));

    // A move each second, and the variation too.
    await tester.tap(find.byTooltip('Play through'));
    final lines = <String>[];
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 1050));
      lines.add(tester.line(id));
    }
    expect(lines, ['e4', 'd4', 'd4 d5', 'e4 e5']);
    await tester.pumpAndSettle();

    // At the end it begins again, until the user takes over.
    await tester.tap(find.byTooltip('Play through'));
    await tester.pump();
    expect(tester.line(id), '');
    await tester.pump(const Duration(milliseconds: 1050));
    expect(tester.line(id), 'e4');
    await tester.pressKey(LogicalKeyboardKey.arrowLeft);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.line(id), '');

    // Only the moves of Black are to be found, so the book plays the others.
    await tester.chooseFromMenu('Guess the move');
    await tester.pump(const Duration(milliseconds: 600));
    expect(tester.line(id), 'e4');
    expect(find.text('What does the book play for Black?'), findsOneWidget);
    await tester.tapMoves(['e7e5']);
    expect(find.text('You found 1 of 1 move at the first attempt.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));

    await tester.startApp(onBoard: false, screen: Screens.desktop);
    await tester.openAt('/books/$id/1');
    expect(size(), greaterThan(before));
  });

  testWidgets('a move on the board goes on in the book, if it is there', (tester) async {
    await tester.startApp(onBoard: false);
    final id = await tester.addBook('1. e4 (1. d4 d5) e5 *');
    await tester.openAt('/books/$id/1');
    final controller = tester.container().read(readerProvider((book: id, number: 1)).notifier);
    controller.playMove(const NormalMove(from: Square.c2, to: Square.c4));
    expect(tester.line(id), '');
    controller.playMove(const NormalMove(from: Square.d2, to: Square.d4));
    expect(tester.line(id), 'd4');
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('turns its own pages, and gives more time to what is written', (tester) async {
    await tester.startApp(onBoard: false);
    final id = await tester.addBook('1. e4 {${'word ' * 20}} e5 2. Nf3 *');
    await tester.openAt('/books/$id/1');
    await tester.tap(find.byTooltip('Play through'));
    await tester.pump(const Duration(milliseconds: 2100));
    expect(tester.line(id), 'e4');
    await tester.pump(const Duration(milliseconds: 2100));
    expect(tester.line(id), 'e4');
    await tester.pump(const Duration(milliseconds: 5000));
    expect(tester.line(id), 'e4 e5');
    await tester.pump(const Duration(milliseconds: 2100));
    expect(tester.line(id), 'e4 e5 Nf3');
    await tester.pumpAndSettle();
    expect(find.byTooltip('Play through'), findsOneWidget);
  });

  testWidgets('lets the user guess the moves', (tester) async {
    await tester.startApp(onBoard: false);
    final id = await tester.addBook('1. e4 e5 2. Nf3 (2. f4) 2... Nc6 *');
    await tester.openAt('/books/$id/1');
    await tester.chooseFromMenu('Guess the move');
    expect(find.text('What does the book play for White?'), findsOneWidget);
    expect(find.textContaining('e5', findRichText: true), findsNothing);
    // Nothing gives the answer away.
    for (final icon in [Icons.chevron_right, Icons.last_page]) {
      expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, icon)).onPressed, isNull);
    }
    for (final key in [LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.end]) {
      await tester.pressKey(key);
      expect(tester.line(id), '', reason: key.keyLabel);
    }

    await tester.tapMoves(['d2d4']);
    expect(find.text('d4 is not in the book here.'), findsOneWidget);
    expect(tester.line(id), '');
    await tester.tapMoves(['e2e4', 'e7e5', 'f2f4']);
    expect(find.textContaining('is in the book too'), findsOneWidget);
    expect(tester.line(id), 'e4 e5');
    await tester.tapMoves(['g1f3']);
    await tester.tapAndSettle(find.text('Show the move'));
    expect(find.text('You found 2 of 4 moves at the first attempt.'), findsOneWidget);
  });

  for (final screen in [Screens.smallPhone, Screens.desktop]) {
    testWidgets('keeps the current move in sight in a long game', variant: platformOf(screen), (
      tester,
    ) async {
      await tester.startApp(onBoard: false, screen: screen);
      final moves = [
        for (var i = 1; i <= 300; i++)
          i.isOdd ? '$i. Nf3 {Comment number $i} Nf6' : '$i. Ng1 (${'$i. e3 h6 '}) $i... Ng8',
      ].join(' ');
      final id = await tester.addBook('$moves *');
      await tester.openAt('/books/$id/1');
      final controller = tester.container().read(readerProvider((book: id, number: 1)).notifier);
      final all = movesInReadingOrder(tester.reader(id).game.start);

      void expectInSight(MoveNode node) {
        final view = tester.getRect(find.byType(BookView));
        final found = find.textContaining(node.numbered.split(' ').first, findRichText: true);
        final isSeen = found.evaluate().any((element) {
          final rect = tester.getRect(find.byElementPredicate((it) => it == element));
          return rect.overlaps(view.deflate(4));
        });
        expect(isSeen, isTrue, reason: node.numbered);
      }

      for (final index in [0, 5, 850, 851, 400, 899, 1, 600]) {
        controller.goTo(all[index]);
        await tester.pumpAndSettle();
        expectInSight(all[index]);
      }
      // The place is saved a moment later.
      await tester.pump(const Duration(seconds: 1));
    });
  }

  testWidgets('a book can be kept at the top, renamed and removed', (tester) async {
    await tester.startApp(onBoard: false);
    await tester.addBook();
    await tester.openScreen('Books');
    await tester.tapAndSettle(find.byTooltip('More: My book'));
    await tester.tapAndSettle(find.text('Keep at the top'));
    expect(tester.container().read(bookShelfProvider).single.isPinned, isTrue);
    expect(find.byIcon(Icons.push_pin), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('More: My book'));
    await tester.tapAndSettle(find.text('Rename'));
    await tester.enterText(find.byType(EditableText), 'Greco');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.byTooltip('More: Greco'));
    await tester.tapAndSettle(find.text('Remove'));
    await tester.tapAndSettle(find.text('Remove'));
    expect(find.textContaining('Read chess books'), findsOneWidget);
    expect(database.select('SELECT * FROM book_games'), isEmpty);
  });

  testWidgets('a position after a null move can be opened on the board', (tester) async {
    await tester.startApp(onBoard: false);
    final id = await tester.addBook('1. e4 e5 2. -- d5 3. d4 *');
    await tester.openAt('/books/$id/1');
    tester.container().read(readerProvider((book: id, number: 1)).notifier).toEnd();
    await tester.pumpAndSettle();
    final position = tester.reader(id).game.position;
    await tester.chooseFromMenu('Open on the board');
    expect(tester.piecesOnBoard, position.board.fen);
    expect(position.turn, Side.black);
  });
}
