import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/features/scan/picture_view.dart';
import 'package:rooklab/pictures/scan_page.dart';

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

  await tester.startApp(
    screen: screen,
    onBoard: false,
    overrides: [
      eyesThatSee(boards, unsure: {Square.c6, Square.f3}),
    ],
  );
  await tester.openAt(scanLocation);
  await check('scan');
  await tester.tapAndSettle(find.text('Paste a picture'));
  await check('scan, without a picture');

  pictures.arrive(await pictureOf(tester, boards));
  await tester.waitForPictures();
  await check('scan, several boards');
  await tap(find.text('Board 3 of 3'));
  await check('scan, an impossible position');
  await back();
  await tap(find.text('Board 1 of 3'));
  await check('scan, a position');
  await tap(find.text('Black at the bottom'));
  await check('scan, from the other side');
  await tap(find.text('Mark another board'));
  await check('scan, a box around a board');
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
}
