import 'dart:async';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chessboard/editor_board.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/entry_tile.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/features/scan/picture_view.dart';
import 'package:rooklab/pictures/picture_sources.dart';
import 'package:rooklab/pictures/scan_page.dart';
import 'package:rooklab/scanner/correct_board.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/studies/studies.dart';

import '../support/app.dart';
import '../support/games.dart';
import '../support/pictures.dart';

const _mate = 'r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR';
const _endgame = '8/5k2/8/3K4/4P3/8/8/8';
final _boards = [Board.parseFen(_mate), Board.parseFen(_endgame)];

final _open = find.widgetWithText(FilledButton, 'Open on the board');
final _eraser = find.bySemanticsLabel('Remove pieces');

extension on WidgetTester {
  String get location => container().read(routerProvider).state.uri.path;
  BoardState get onBoard => container().read(boardControllerProvider);

  /// What is on the board that can be corrected.
  String get corrected => widget<EditorBoard>(find.byType(EditorBoard)).board.fen;
  List<String> get ringed => [
    for (final square in widget<EditorBoard>(find.byType(EditorBoard)).ringed.squares) square.name,
  ];

  /// The middle of a square on the board that can be corrected.
  Offset centreOf(String name) {
    final EditorBoard(:orientation) = widget(find.byType(EditorBoard));
    final square = Square.fromName(name);
    final board = getRect(find.byType(EditorBoard));
    final (column, row) = orientation == Side.white
        ? (square.file, 7 - square.rank)
        : (7 - square.file, square.rank);
    return board.topLeft + Offset(column + 0.5, row + 0.5) * (board.width / 8);
  }

  /// Another app shares a picture of these [boards].
  Future<void> share(List<Board> boards) async {
    pictures.arrive(await pictureOf(this, boards));
    await waitForPictures();
  }

  /// Waits until the page is looking at a picture, and not until it is done.
  Future<void> waitToLook() async {
    for (var i = 0; i < 20; i++) {
      await pump(const Duration(milliseconds: 50));
    }
    expect(find.text('Looking for boards'), findsOneWidget);
  }

  Future<void> see(Finder finder) async {
    await ensureVisible(finder);
    await pumpAndSettle();
  }

  Future<void> tapInView(Finder finder) async {
    await see(finder);
    await tapAndSettle(finder);
  }
}

void main() {
  group('a picture', () {
    testWidgets('comes from the camera, or from the photos', (tester) async {
      final photo = await pictureOf(tester, [_boards.first]);
      for (final way in ['Take a photo', 'Choose a picture']) {
        Future<Uint8List?> get() async => photo;
        await tester.startApp(
          onBoard: false,
          overrides: [
            eyesThatSee([_boards.first]),
            takePhotoProvider.overrideWithValue(get),
            choosePictureProvider.overrideWithValue(get),
          ],
        );
        await tester.openAt(scanLocation);
        await tester.tapAndWait(find.text(way));
        expect(tester.corrected, _mate);
      }
    });

    testWidgets('can be pasted, with a button or the keyboard', variant: windows, (tester) async {
      await tester.startApp(
        onBoard: false,
        screen: Screens.desktop,
        overrides: [
          eyesThatSee([_boards.first]),
        ],
      );
      await tester.openAt(scanLocation);
      expect(find.text('Take a photo'), findsNothing);
      await tester.tapAndSettle(find.text('Paste a picture'));
      expect(find.text('There is no picture on the clipboard.'), findsOneWidget);

      pictures.clipboard = await pictureOf(tester, [_boards.first]);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.waitForPictures();
      expect(tester.corrected, _mate);
    });

    testWidgets('is what is on all screens, on Windows', variant: windows, (tester) async {
      Future<List<FoundBoard>> look(Picture picture) async => [
        // The second screen has a board, and the first has none.
        if (picture.width == 200) foundBoard(_boards.first),
      ];
      Picture screen(int width) =>
          Picture(width: width, height: 100, pixels: Uint8List(width * 100 * 4));
      await tester.startApp(
        onBoard: false,
        screen: Screens.desktop,
        overrides: [findBoardsProvider.overrideWithValue(look)],
      );
      await tester.openAt(scanLocation);
      await tester.tapAndSettle(find.text('Scan the screen'));
      expect(find.textContaining('The screen could not be read.'), findsOneWidget);

      pictures.screens = [screen(100), screen(200)];
      await tester.tapAndWait(find.text('Scan the screen'));
      expect(tester.corrected, _mate);

      // Without a board, the user says on which screen it is.
      pictures.screens = [screen(100), screen(150)];
      await tester.tapAndSettle(find.byType(BackButton));
      await tester.tapAndWait(find.text('Scan the screen'));
      expect(tester.widget<BoxInPicture>(find.byType(BoxInPicture)).image.width, 100);
      await tester.tapAndSettle(find.text('Screen 2'));
      expect(tester.widget<BoxInPicture>(find.byType(BoxInPicture)).image.width, 150);
    });

    testWidgets('comes from other apps, whether this one is open or not', (tester) async {
      final closed = FakePictures()..arrive(await pictureOf(tester, [_boards.first]));
      await tester.startApp(
        onBoard: false,
        settles: false,
        withPictures: closed,
        overrides: [
          eyesThatSee([_boards.first]),
        ],
      );
      await tester.waitForPictures();
      expect(tester.corrected, _mate);

      await tester.openAt('/settings');
      await tester.share([_boards.first]);
      expect(tester.location, scanLocation);
      expect(tester.corrected, _mate);
    });

    testWidgets('that was taken while the app was closed is not lost', (tester) async {
      final photo = await pictureOf(tester, [_boards.first]);
      await tester.startApp(
        onBoard: false,
        settles: false,
        withPictures: FakePictures()..lostPhoto = photo,
        overrides: [
          eyesThatSee([_boards.first]),
        ],
      );
      await tester.waitForPictures();
      expect(tester.corrected, _mate);
    });

    testWidgets('that cannot be read says so', (tester) async {
      await tester.startApp(
        onBoard: false,
        overrides: [
          eyesThatSee([_boards.first]),
          takePhotoProvider.overrideWithValue(() => throw PlatformException(code: 'no camera')),
          choosePictureProvider.overrideWithValue(() async => null),
        ],
      );
      pictures.arrive(Uint8List.fromList([1, 2, 3]));
      await tester.waitForPictures();
      expect(find.text('This is not a picture that RookLab can read.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Take a photo'));
      expect(find.text('RookLab cannot open the camera.'), findsOneWidget);
      // Somebody who changes their mind needs no message.
      await tester.openAt('/training');
      await tester.openAt(scanLocation);
      await tester.tapAndSettle(find.text('Choose a picture'));
      expect(find.text('Scan a board'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline), findsNothing);

      pictures.isBroken = true;
      pictures.arrive(Uint8List(0));
      await tester.waitForPictures();
      expect(find.text('This is not a picture that RookLab can read.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Paste a picture'));
      expect(find.text('This is not a picture that RookLab can read.'), findsOneWidget);
    });

    testWidgets('that RookLab fails to look at ends in a message', (tester) async {
      Future<List<FoundBoard>> Function() look = () => throw StateError('no eyes');
      await tester.startApp(
        onBoard: false,
        overrides: [findBoardsProvider.overrideWithValue((_) => look())],
      );
      const message = 'Something went wrong while RookLab looked at this picture.';
      await tester.share([_boards.first]);
      expect(
        tester.takeException(),
        isStateError,
        reason: 'whoever counts errors has to hear of it',
      );
      expect(find.textContaining(message), findsOneWidget);
      expect(find.text('Choose a picture'), findsOneWidget);

      // It can also be that nobody answers.
      var asked = 0;
      look = () {
        asked++;
        return Completer<List<FoundBoard>>().future;
      };
      Future<void> waitToAsk(int times) async {
        while (asked < times) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(find.text('Looking for boards'), findsOneWidget);
      }

      pictures.arrive(await pictureOf(tester, [_boards.first]));
      await waitToAsk(1);
      expect(find.textContaining(message), findsNothing);
      await tester.pump(const Duration(minutes: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isA<TimeoutException>());
      expect(find.textContaining(message), findsOneWidget);

      // Nobody hears of it who has gone back.
      pictures.arrive(await pictureOf(tester, [_boards.first]));
      await waitToAsk(2);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 2));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isA<TimeoutException>());
      expect(find.textContaining(message), findsNothing);
    });

    testWidgets('of the screen that fails ends in a message', variant: windows, (tester) async {
      await tester.startApp(onBoard: false, screen: Screens.desktop);
      await tester.openAt(scanLocation);
      pictures.isBroken = true;
      await tester.tapAndWait(find.text('Scan the screen'));
      expect(tester.takeException(), isA<PlatformException>());
      expect(find.textContaining('The screen could not be read.'), findsOneWidget);
      expect(find.text('Scan the screen'), findsOneWidget);
    });

    testWidgets('that is none leaves the one before', (tester) async {
      await tester.startApp(onBoard: false, overrides: [eyesThatSee(_boards)]);
      await tester.share(_boards);
      pictures.arrive(Uint8List.fromList([1, 2, 3]));
      await tester.waitForPictures();
      expect(find.text('This is not a picture that RookLab can read.'), findsOneWidget);
      expect(find.byType(MiniBoard), findsNWidgets(2));
      // So does one that somebody does not wait for.
      pictures.arrive(await pictureOf(tester, _boards));
      await tester.waitToLook();
      await tester.tap(find.byType(BackButton));
      await tester.waitForPictures();
      expect(find.byType(MiniBoard), findsNWidgets(2));
    });

    testWidgets('can be left while RookLab looks at it', (tester) async {
      await tester.startApp(
        onBoard: false,
        overrides: [
          eyesThatSee([_boards.first]),
        ],
      );
      pictures.arrive(await pictureOf(tester, [_boards.first]));
      await tester.waitToLook();
      await tester.tap(find.byType(BackButton));
      await tester.waitForPictures();
      expect(find.text('Choose a picture'), findsOneWidget);
      expect(find.byType(EditorBoard), findsNothing);
    });
  });

  group('the boards', () {
    testWidgets('can be chosen in the list and in the picture', (tester) async {
      await tester.startApp(onBoard: false, overrides: [eyesThatSee(_boards)]);
      await tester.share(_boards);
      expect(find.text('Choose a board'), findsOneWidget);
      expect(find.byType(MiniBoard), findsNWidgets(2));
      await tester.tapInView(find.text('Board 2 of 2'));
      expect(tester.corrected, _endgame);

      // The others are still there.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      final picture = tester.getRect(find.byType(RawImage));
      final BoardsInPicture(:image, :boards) = tester.widget(find.byType(BoardsInPicture));
      final scale = picture.width / image.width;
      final middle = (boards.first[0] + boards.first[2]) / 2;
      // Between them is nothing to choose.
      await tester.tapAt(picture.topLeft + const Offset(4, 4));
      await tester.pumpAndSettle();
      expect(find.text('Choose a board'), findsOneWidget);
      await tester.tapAt(picture.topLeft + middle * scale);
      await tester.pumpAndSettle();
      expect(tester.corrected, _mate);
    });

    testWidgets('are beside the picture on a desktop', variant: windows, (tester) async {
      await tester.startApp(
        onBoard: false,
        screen: Screens.desktop,
        overrides: [eyesThatSee(_boards)],
      );
      await tester.share(_boards);
      expect(
        tester.getRect(find.byType(RawImage)).right,
        lessThan(tester.getRect(find.byType(MiniBoard).first).left),
      );
      await tester.tapAndSettle(find.text('Board 1 of 2'));
      // So are the picture and the board to correct.
      final picture = tester.getRect(find.byType(FlatBoard));
      final board = tester.getRect(find.byType(EditorBoard));
      expect(picture.right, lessThan(board.left));
      expect(picture.size, board.size);
    });

    testWidgets('can be marked if none was found, also at an angle', (tester) async {
      final looked = <Picture>[];
      await tester.startApp(
        onBoard: false,
        overrides: [
          findBoardsProvider.overrideWithValue((picture) async {
            looked.add(picture);
            if (looked.length == 1) return const [];
            // All of the box, without what is around it.
            final side = picture.width.toDouble();
            final edge = side * 0.06 / 1.12;
            return [
              FoundBoard(
                corners: [
                  Offset(edge, edge),
                  Offset(side - edge, edge),
                  Offset(side - edge, side - edge),
                  Offset(edge, side - edge),
                ],
                squares: [
                  for (final square in Square.values)
                    (piece: _boards.first.pieceAt(square), certainty: 1.0, isMarked: false),
                ],
              ),
            ];
          }),
        ],
      );
      await tester.share([_boards.first]);
      expect(find.textContaining('No board was found.'), findsOneWidget);

      BoxInPicture box() => tester.widget(find.byType(BoxInPicture));
      final picture = tester.getRect(find.byType(RawImage));
      final scale = picture.width / box().image.width;
      Offset onScreen(Offset place) => picture.topLeft + place * scale;
      // A new box, from one corner to the other.
      await tester.dragFrom(onScreen(const Offset(200, 150)), const Offset(60, 80) * scale);
      await tester.pumpAndSettle();
      expect(box().corners.first, offsetMoreOrLessEquals(const Offset(200, 150), epsilon: 0.1));
      expect(box().corners[2], offsetMoreOrLessEquals(const Offset(260, 230), epsilon: 0.1));
      // Its corners can be pulled, but not so far that it is no box any more.
      await tester.dragFrom(onScreen(const Offset(260, 230)), const Offset(30, 50) * scale);
      await tester.pumpAndSettle();
      expect(box().corners[2], offsetMoreOrLessEquals(const Offset(290, 280), epsilon: 0.1));
      await tester.dragFrom(onScreen(const Offset(290, 280)), const Offset(-200, -200) * scale);
      await tester.pumpAndSettle();
      expect(box().corners[2].dx, greaterThan(200));
      final corners = box().corners;

      await tester.tapAndWait(find.text('Read this board'));
      expect(looked, hasLength(2));
      expect(tester.corrected, _mate);
      final flat = tester.widget<FlatBoard>(find.byType(FlatBoard)).corners;
      for (final (index, corner) in corners.indexed) {
        expect(flat[index], offsetMoreOrLessEquals(corner, epsilon: 1));
      }
    });

    testWidgets('that fail to be read can be set up by hand', (tester) async {
      var looks = 0;
      await tester.startApp(
        onBoard: false,
        overrides: [
          findBoardsProvider.overrideWithValue(
            (_) async => looks++ == 0 ? const [] : throw StateError('no eyes'),
          ),
        ],
      );
      await tester.share([_boards.first]);
      await tester.tapAndWait(find.text('Read this board'));
      expect(tester.takeException(), isStateError);
      expect(find.textContaining('Nothing could be read there.'), findsOneWidget);
      expect(tester.corrected, Board.empty.fen);
    });

    testWidgets('that were marked are beside those that were found', (tester) async {
      await tester.startApp(
        onBoard: false,
        overrides: [
          // The second board is only found once it is marked.
          findBoardsProvider.overrideWithValue(
            (picture) async => [
              FoundBoard(
                corners: picture.width == picture.height
                    ? const [Offset(50, 50), Offset(350, 50), Offset(350, 350), Offset(50, 350)]
                    : cornersOfBoard(0),
                squares: [
                  for (final square in Square.values)
                    (
                      piece: _boards[picture.width == picture.height ? 1 : 0].pieceAt(square),
                      certainty: 1.0,
                      isMarked: false,
                    ),
                ],
              ),
            ],
          ),
        ],
      );
      Future<void> mark(List<Offset> corners) async {
        await tester.tapInView(find.text('Mark another board'));
        final picture = tester.getRect(find.byType(RawImage));
        final scale =
            picture.width / tester.widget<BoxInPicture>(find.byType(BoxInPicture)).image.width;
        await tester.dragFrom(
          picture.topLeft + corners[0] * scale,
          (corners[2] - corners[0]) * scale,
        );
        await tester.pumpAndSettle();
      }

      await tester.share(_boards);
      expect(tester.corrected, _mate);
      await mark(cornersOfBoard(1));
      // Back from there leads to the board that was found.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.corrected, _mate);
      await mark(cornersOfBoard(1));
      await tester.tapAndWait(find.text('Read this board'));
      expect(tester.corrected, _endgame);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(MiniBoard), findsNWidgets(2));

      // The same board once more takes the place of the one before.
      await mark(cornersOfBoard(0));
      await tester.tapAndWait(find.text('Read this board'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(MiniBoard), findsNWidgets(2));
      // Without any pieces, it does not.
      await mark(cornersOfBoard(0));
      await tester.tapInView(find.text('Set it up yourself'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(MiniBoard), findsNWidgets(2));
    });

    testWidgets('can be kept as studies at once', (tester) async {
      final impossible = _boards.last.removePieceAt(Square.f7);
      final boards = [..._boards, impossible, _boards.first];
      await tester.startApp(
        onBoard: false,
        overrides: [
          eyesThatSee(boards, unsure: {Square.a1, Square.a2}),
        ],
      );
      await tester.share(boards);
      expect(find.text('2 squares to check'), findsNWidgets(3));
      expect(find.text('Not possible in chess yet'), findsOneWidget);

      // What was corrected stays corrected.
      await tester.tapInView(find.text('Board 2 of 4'));
      await tester.tapInView(_eraser);
      await tester.tapAt(tester.centreOf('e4'));
      await tester.pumpAndSettle();
      await tester.tapInView(find.bySemanticsLabel('White rook'));
      await tester.tapAt(tester.centreOf('a1'));
      await tester.pumpAndSettle();
      await tester.tapInView(find.text('Black at the bottom'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('2 squares to check'), findsNWidgets(2));
      await tester.tapInView(find.text('Board 2 of 4'));
      expect(tester.ringed, ['h7']);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.tapInView(find.text('Keep several as studies'));
      // The one that is not possible cannot be chosen.
      expect(find.text('3 selected'), findsOneWidget);
      await tester.tapInView(find.text('Board 3 of 4'));
      expect(find.text('3 selected'), findsOneWidget);
      await tester.tapInView(find.text('Board 4 of 4'));
      expect(find.text('Keep 2 studies'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Cancel'));
      expect(find.text('Choose a board'), findsOneWidget);

      await tester.tapInView(find.text('Keep several as studies'));
      await tester.tapInView(find.text('Board 1 of 4'));
      await tester.tapInView(find.text('Board 1 of 4'));
      // In the picture as well.
      await tester.see(find.byType(RawImage));
      final picture = tester.getRect(find.byType(RawImage));
      final shown = tester.widget<BoardsInPicture>(find.byType(BoardsInPicture));
      expect(shown.chosen, {0, 1, 3});
      Future<void> tapInPicture(int index) async {
        final [a, _, c, _] = shown.boards[index];
        await tester.tapAt(picture.topLeft + (a + c) / 2 * (picture.width / shown.image.width));
        await tester.pumpAndSettle();
      }

      await tapInPicture(2);
      await tapInPicture(3);
      expect(find.text('2 selected'), findsOneWidget);

      await tester.tapAndSettle(find.text('Keep 2 studies'));
      // Somebody can change their mind.
      await tester.tapAndSettle(find.text('Cancel'));
      expect(tester.container().read(studiesProvider), isEmpty);
      await tester.tapAndSettle(find.text('Keep 2 studies'));
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Save'));
      expect(find.text('2 studies kept'), findsOneWidget);
      expect(find.text('Choose a board'), findsOneWidget);
      final studies = {for (final it in tester.container().read(studiesProvider)) it.name: it};
      expect(studies.keys, unorderedEquals(['Scanned position 1', 'Scanned position 2']));
      expect(studies['Scanned position 1']!.game.position.board.fen, _mate);
      expect(studies['Scanned position 1']!.side, Side.white);
      final second = studies['Scanned position 2']!;
      expect(second.game.position.board.fen, '7R/8/8/8/4K3/8/2k5/8');
      expect(second.side, Side.black);
    });

    testWidgets('can be set up beside the picture if nothing can be read', (tester) async {
      await tester.startApp(onBoard: false, overrides: [eyesThatSee(const [])]);
      await tester.share([_boards.first]);
      await tester.tapAndWait(find.text('Read this board'));
      expect(tester.corrected, Board.empty.fen);
      expect(find.textContaining('Nothing could be read there.'), findsOneWidget);
      expect(tester.widget<FilledButton>(_open).enabled, isFalse);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tapInView(find.text('Set it up yourself'));
      for (final (piece, square) in [
        ('White king', 'e1'),
        ('Black king', 'e8'),
        ('White pawn', 'e2'),
      ]) {
        await tester.tapInView(find.bySemanticsLabel(piece));
        await tester.tapAt(tester.centreOf(square));
        await tester.pumpAndSettle();
      }
      await tester.tapInView(_open);
      expect(tester.piecesOnBoard, '4k3/8/8/8/8/8/4P3/4K3');
    });
  });

  group('the position', () {
    testWidgets('can be corrected, and then opened', (tester) async {
      await tester.startApp(
        onBoard: false,
        overrides: [
          eyesThatSee([_boards.first], unsure: {Square.c6, Square.d3}),
        ],
      );
      await tester.share([_boards.first]);
      expect(tester.ringed, ['d3', 'c6']);
      expect(find.textContaining('These squares are not certain: c6, d3.'), findsOneWidget);

      await tester.tapInView(_eraser);
      await tester.tapAt(tester.centreOf('c6'));
      await tester.pumpAndSettle();
      expect(tester.ringed, ['d3']);
      await tester.tapInView(find.bySemanticsLabel('White knight'));
      await tester.tapAt(tester.centreOf('d3'));
      await tester.pumpAndSettle();
      expect(tester.ringed, isEmpty);
      expect(find.textContaining('Compare it with the picture.'), findsOneWidget);

      await tester.tapInView(find.text('Black O-O-O'));
      await tester.tapInView(find.text('Black to move'));
      await tester.tapInView(_open);
      expect(tester.location, boardLocation);
      expect(
        tester.onBoard.game.position.fen,
        'r1bqkb1r/pppp1ppp/5n2/4p2Q/2B1P3/3N4/PPPP1PPP/RNB1K1NR b KQk - 0 1',
      );

      // The picture is still there, for the next board of it.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(FlatBoard), findsOneWidget);
    });

    testWidgets('can be seen from the other side', (tester) async {
      await tester.startApp(
        onBoard: false,
        overrides: [
          eyesThatSee([_boards.last], unsure: {Square.a1}),
        ],
      );
      await tester.share([_boards.last]);
      await tester.tapInView(find.text('Black at the bottom'));
      // What was on a1 is on h8, and on the screen it stays where it is.
      expect(tester.corrected, '8/8/8/3P4/4K3/8/2k5/8');
      expect(tester.ringed, ['h8']);
      expect(tester.widget<EditorBoard>(find.byType(EditorBoard)).orientation, Side.black);
      await tester.tapInView(_open);
      expect(tester.onBoard.orientation, Side.black);
    });

    testWidgets('has to be possible in chess', (tester) async {
      final board = _boards.last.removePieceAt(Square.f7);
      await tester.startApp(
        onBoard: false,
        overrides: [
          eyesThatSee([board]),
        ],
      );
      await tester.share([board]);
      await tester.see(_open);
      expect(tester.widget<FilledButton>(_open).enabled, isFalse);
      expect(find.byIcon(Icons.info_outline), findsOneWidget);
    });

    testWidgets('can be played, kept, and looked for in the games', (tester) async {
      await tester.startApp(
        onBoard: false,
        overrides: [
          eyesThatSee([_boards.last], turn: Side.black),
        ],
      );
      tester.addOperaGame();
      await tester.share([_boards.last]);
      await tester.tapInView(find.text('Keep as a study'));
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Save'));
      final [study] = tester.container().read(studiesProvider);
      expect(study.name, 'Scanned position');
      expect(study.game.position.fen, '$_endgame b - - 0 1');

      await tester.tapInView(find.text('Find in my games'));
      expect(find.byType(Dialog), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();

      await tester.tapInView(find.text('Play against the computer'));
      expect(tester.location, '/play');
      expect(tester.container().read(playStartProvider)?.position.fen, '$_endgame b - - 0 1');
    });

    testWidgets('can be compared with the whole picture', (tester) async {
      await tester.startApp(onBoard: false, overrides: [eyesThatSee(_boards)]);
      await tester.share(_boards);
      await tester.tapInView(find.text('Board 1 of 2'));
      await tester.tapAndSettle(find.byType(FlatBoard));
      expect(find.byType(InteractiveViewer), findsOneWidget);
      await tester.tapAndSettle(find.byType(CloseButton));
      expect(find.byType(InteractiveViewer), findsNothing);
      // There may be another board that was not found.
      await tester.tapInView(find.text('Mark another board'));
      expect(find.byType(BoxInPicture), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Choose a board'), findsOneWidget);
      await tester.tapInView(find.text('Mark another board'));
      expect(find.byType(BoxInPicture), findsOneWidget);
    });
  });

  testWidgets('another page can have a board corrected', (tester) async {
    await tester.startApp(onBoard: false);
    final found = foundBoard(_boards.last);
    final file = await pictureOf(tester, [_boards.last]);
    final picture = (await tester.runAsync(() => Picture.read(file)))!;
    CorrectedBoard? answer;
    Future<void> ask() async {
      final asked = tester.container().read(correctBoardProvider)(picture, found);
      answer = null;
      unawaited(asked.then((it) => answer = it));
      await tester.waitForPictures();
    }

    await ask();
    await tester.tapInView(find.text('Black to move'));
    await tester.tapInView(find.text('Use this position'));
    expect(answer?.position.fen, '$_endgame b - - 0 1');
    expect(answer?.bottom, Side.white);

    await ask();
    await tester.tapAndSettle(find.byType(BackButton).last);
    expect(answer, isNull);
    expect(find.text('Use this position'), findsNothing);
  });

  group('leads there', () {
    testWidgets('from the first page, the board menu and the dialog', (tester) async {
      await tester.startApp(onBoard: false);
      tester.addOperaGame();
      await tester.pumpAndSettle();
      await tester.tapInView(find.widgetWithText(EntryTile, 'Scan a board'));
      expect(tester.location, scanLocation);
      await tester.tapAndSettle(find.byType(BackButton));
      expect(tester.location, '/training');

      await tester.tapAndSettle(find.text('Board'));
      await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'Scan a board'));
      expect(tester.location, scanLocation);

      await tester.openBoard();
      await tester.chooseFromMenu('Load a game or position');
      await tester.tapAndSettle(find.widgetWithText(OutlinedButton, 'Scan a board'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.location, scanLocation);
    });

    testWidgets('with a picture on the clipboard', variant: windows, (tester) async {
      final clipboard = FakeClipboard(tester.binding.defaultBinaryMessenger);
      await tester.startApp(
        screen: Screens.desktop,
        overrides: [
          eyesThatSee([_boards.first]),
        ],
      );
      pictures.clipboard = await pictureOf(tester, [_boards.first]);
      Future<void> paste() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.waitForPictures();
      }

      await paste();
      expect(tester.location, scanLocation);
      expect(tester.corrected, _mate);

      // Some programs copy a text and a picture of it.
      await tester.openBoard();
      clipboard.text = '1. e4 e5';
      await paste();
      expect(find.byType(AlertDialog), findsOneWidget);
      expect(tester.location, boardLocation);

      clipboard.text = null;
      await tester.tapAndWait(find.text('Paste'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.corrected, _mate);
    });
  });

  testWidgets('a large picture is given back', (tester) async {
    await tester.startApp(
      onBoard: false,
      overrides: [
        eyesThatSee([_boards.first]),
      ],
    );
    await tester.share([_boards.first]);
    final ui.Image image = tester.widget<FlatBoard>(find.byType(FlatBoard)).image;
    expect(image.debugDisposed, isFalse);
    await tester.openAt('/training');
    expect(image.debugDisposed, isTrue);
  });
}
