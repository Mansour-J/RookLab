import 'dart:async';
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/features/scan/picture_view.dart';
import 'package:rooklab/pictures/scan_page.dart';
import 'package:rooklab/scanner/correct_board.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/picture.dart';

import 'app.dart';
import 'pictures.dart';

/// Visits everything that the page for pictures can show, and the dialog that shares a position, and calls [check] there.
Future<void> onScan(
  WidgetTester tester,
  Size screen,
  Future<void> Function(String name) check,
) async {
  final boards = [
    for (final pieces in [
      'r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR',
      '8/5k2/8/3K4/4P3/8/8/8',
      // Without a black king, this is no position.
      '8/8/8/3K4/4P3/8/8/8',
    ])
      Board.parseFen(pieces),
  ];
  Future<void> tap(Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(finder);
  }

  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  // Nobody sees anything until the test says so.
  final looksUp = Completer<void>();
  final found = [
    for (final (index, board) in boards.indexed)
      foundBoard(board, at: index, unsure: {Square.c6, Square.f3}),
  ];
  await tester.startApp(
    screen: screen,
    onBoard: false,
    overrides: [
      findBoardsProvider.overrideWithValue((picture) async {
        await looksUp.future;
        // A part of the page is smaller, and so is a screen.
        return picture.width == boardGap + 2 * (boardSide + boardGap) ? found : const [];
      }),
    ],
  );
  await tester.openAt(scanLocation);
  await check('scan');
  await tap(find.text('Paste a picture'));
  expect(find.text('There is no picture on the clipboard.').hitTestable(), findsOneWidget);
  await check('scan, without a picture');

  final page = await pictureOf(tester, boards);
  pictures.arrive(page);
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  await check('scan, looking');
  looksUp.complete();
  await tester.waitForPictures();
  await check('scan, several boards');
  await tap(find.text('Keep several as studies'));
  await check('scan, the boards to keep');
  await tap(find.text('Keep 2 studies'));
  await check('scan, keep several boards');
  await tester.tapAndSettle(find.text('Cancel'));
  await back();
  await tap(find.text('Board 3 of 3'));
  await check('scan, an impossible position');
  await back();
  await tap(find.text('Board 1 of 3'));
  await check('scan, a position');
  await tap(find.text('Black at the bottom'));
  await check('scan, from the other side');
  await tap(find.text('Mark another board'));
  await check('scan, a box around a board');
  await tester.tapAndWait(find.text('Read this board'));
  await check('scan, nothing in the box');
  await back();
  await tap(find.text('Board 1 of 3'));
  await tap(find.text('Share this position'));
  await tester.waitForPictures();
  await check('a position to share');
  await tester.ensureVisible(find.text('Open in Lichess'));
  await tester.pumpAndSettle();
  // There is so little room on a phone held sideways that some buttons are always half out of sight.
  if (screen != Screens.phoneSideways) await check('a position to share, further down');
  await tester.tapAndSettle(find.text('Close'));
  await tap(find.byType(FlatBoard));
  await check('scan, the whole picture');
  await back();

  // On a computer there can be more than one screen.
  if (screen == Screens.desktop) {
    await tester.openAt('/training');
    await tester.openAt(scanLocation);
    final empty = Picture(
      width: 600,
      height: 600,
      pixels: Uint8List(600 * 600 * 4)..fillRange(0, 600 * 600 * 4, 255),
    );
    pictures.screens = [empty, empty];
    await tester.tapAndWait(find.text('Scan the screen'));
    await check('scan, two screens without a board');
  }

  // The reader of books shows a page of its own.
  final picture = (await tester.runAsync(() => Picture.read(page)))!;
  unawaited(tester.container().read(correctBoardProvider)(picture, found.first));
  await tester.waitForPictures();
  await check('a board of another page to correct');
  await back();
}
