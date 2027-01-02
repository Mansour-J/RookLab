import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/share/position_picture.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/updates/open_page.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/pictures.dart';

const _fen = 'r1bqkbnr/pppp1ppp/2n5/1B2p3/4P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 3 3';
final _dialog = find.text('Share this position');

Finder _button(String label) => find.widgetWithText(OutlinedButton, label);

extension on WidgetTester {
  PositionPicture get picture =>
      widgetList<CustomPaint>(find.byType(CustomPaint))
          .map((it) => it.painter)
          .whereType<PositionPicture>()
          .single;

  /// Opens the dialog, with the Ruy Lopez on the board.
  Future<void> openDialog() async {
    await show(Game().playAll(['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5']));
    await chooseFromMenu('Share this position');
    final copy = _button('Copy the picture');
    await waitForPictures(isMissing: () => !widget<OutlinedButton>(copy).enabled);
  }

  Future<void> tapInView(Finder finder) async {
    await ensureVisible(finder);
    await pumpAndSettle();
    await tapAndSettle(finder);
  }
}

void main() {
  testWidgets('a position is given to another app as a picture', (tester) async {
    await tester.startApp();
    await tester.openDialog();
    await tester.ensureVisible(find.text('Share the picture'));
    await tester.tapAndWait(find.text('Share the picture'));
    final png = pictures.shared['position.png']!;
    final picture = (await tester.runAsync(() => Picture.read(png)))!;
    expect(picture.width, greaterThan(1000));
    expect(picture.height, greaterThan(picture.width));

    // Whoever gets it can read it again: here are our own eyes.
    final found = (await tester.runAsync(
      () => tester.container().read(findBoardsProvider)(picture),
    ))!;
    expect(found.single.board.fen, _fen.split(' ').first);
  });

  testWidgets('the picture says what the user wants', (tester) async {
    await tester.startApp();
    await tester.openDialog();
    expect(tester.picture.turn?.text, 'Black to move');
    expect(tester.picture.fen, isNull);
    final size = tester.picture.size;

    await tester.tapInView(find.widgetWithText(FilterChip, 'FEN'));
    expect(tester.picture.fen, _fen);
    expect(tester.picture.size.height, greaterThan(size.height));
    await tester.tapInView(find.widgetWithText(FilterChip, 'Whose turn it is'));
    expect(tester.picture.turn, isNull);
    await tester.tapInView(find.text('Black at the bottom'));
    expect(tester.picture.orientation.name, 'black');
    await tester.tapAndSettle(find.text('Close'));
    expect(_dialog, findsNothing);
  });

  testWidgets('the picture can be copied and saved', variant: windows, (tester) async {
    final saved = <String, Uint8List>{};
    var saves = true;
    await tester.startApp(
      screen: Screens.desktop,
      overrides: [
        saveFileProvider.overrideWithValue((name, bytes) async {
          if (saves) saved[name] = bytes;
          return saves;
        }),
      ],
    );
    await tester.openDialog();
    expect(find.text('Share the picture'), findsNothing);
    await tester.tapAndWait(_button('Copy the picture'));
    expect(pictures.clipboard, isNotNull);
    expect(_dialog, findsNothing);
    expect(find.text('The picture was copied'), findsOneWidget);

    await tester.openDialog();
    saves = false;
    await tester.tapAndWait(_button('Save the picture'));
    expect(_dialog, findsOneWidget, reason: 'the user has changed their mind');
    saves = true;
    await tester.tapAndWait(_button('Save the picture'));
    expect(saved.keys, ['position.png']);
    expect(find.text('The picture was saved'), findsOneWidget);

    await tester.openDialog();
    pictures.isBroken = true;
    await tester.tapAndWait(_button('Copy the picture'));
    expect(find.textContaining('That did not work.'), findsOneWidget);
  });

  testWidgets('it can be copied as text, and opened elsewhere', (tester) async {
    final clipboard = FakeClipboard(tester.binding.defaultBinaryMessenger);
    final opened = <Uri>[];
    var works = true;
    await tester.startApp(
      overrides: [
        openPageProvider.overrideWithValue((page) async {
          opened.add(page);
          return works;
        }),
      ],
    );
    await tester.openDialog();
    await tester.tapInView(_button('Copy the position (FEN)'));
    expect(clipboard.text, _fen);
    expect(find.text('The position was copied'), findsOneWidget);
    expect(opened, isEmpty);

    for (final label in ['Open in Lichess', 'Open in Chess.com']) {
      await tester.openDialog();
      await tester.tapInView(_button(label));
      expect(_dialog, findsNothing);
    }
    expect(opened, [
      Uri.parse('https://lichess.org/analysis/standard/${_fen.replaceAll(' ', '_')}'),
      Uri.https('www.chess.com', '/analysis', {'fen': _fen}),
    ]);

    // Black can be at the bottom there too.
    opened.clear();
    for (final label in ['Open in Lichess', 'Open in Chess.com']) {
      await tester.openDialog();
      await tester.tapInView(find.text('Black at the bottom'));
      await tester.tapInView(_button(label));
    }
    expect(opened.first.queryParameters, {'color': 'black'});
    expect(opened.last.queryParameters, {'fen': _fen, 'flip': 'true'});

    opened.clear();
    works = false;
    await tester.openDialog();
    final videos = find.textContaining('Videos about Ruy Lopez');
    await tester.tapInView(videos);
    expect(opened.single.host, 'www.youtube.com');
    expect(opened.single.queryParameters['search_query'], startsWith('chess Ruy Lopez'));
    // Without a browser, the address is on the clipboard.
    expect(clipboard.text, '${opened.single}');
  });

  testWidgets('a position without an opening has no videos', (tester) async {
    await tester.startApp();
    await tester.show(gameFrom('8/5k2/8/3K4/4P3/8/8/8 w - - 0 1'));
    await tester.chooseFromMenu('Share this position');
    await tester.waitForPictures();
    expect(find.textContaining('Videos about'), findsNothing);
  });
}
