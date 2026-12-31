import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_layout.dart';

typedef _Rects = ({Rect header, Rect board, Rect controls, Rect moves});

Future<_Rects> _layOut(
  WidgetTester tester,
  Size room, {
  double header = 56,
  double controls = 48,
  double controlsHeight = 56,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(4000, 2000);
  addTearDown(tester.view.reset);
  const headerKey = Key('header');
  const boardKey = Key('board');
  const controlsKey = Key('controls');
  const movesKey = Key('moves');
  await tester.pumpWidget(
    MaterialApp(
      home: Center(
        child: SizedBox.fromSize(
          size: room,
          child: BoardLayout(
            header: SizedBox(key: headerKey, height: header),
            board: const SizedBox.expand(key: boardKey),
            controls: SizedBox(key: controlsKey, height: controls),
            controlsHeight: controlsHeight,
            moves: const SizedBox.expand(key: movesKey),
          ),
        ),
      ),
    ),
  );
  expect(tester.takeException(), isNull);

  final origin = tester.getTopLeft(find.byType(BoardLayout));
  Rect visible(Key key) {
    // The bars are in a scroll view, which has the size that there is room for.
    final bar = find.ancestor(of: find.byKey(key), matching: find.byType(SingleChildScrollView));
    return tester.getRect(bar.evaluate().isEmpty ? find.byKey(key) : bar).shift(-origin);
  }

  return (
    header: visible(headerKey),
    board: visible(boardKey),
    controls: visible(controlsKey),
    moves: visible(movesKey),
  );
}

void main() {
  testWidgets('puts everything above and below the board when there is more height', (
    tester,
  ) async {
    final (:header, :board, :controls, :moves) = await _layOut(tester, const Size(400, 800));
    expect(header, const Rect.fromLTWH(0, 0, 400, 56));
    expect(board, const Rect.fromLTWH(0, 56, 400, 400));
    expect(controls, const Rect.fromLTWH(0, 456, 400, 48));
    expect(moves, const Rect.fromLTRB(0, 504, 400, 800));
  });

  testWidgets('puts everything beside the board when there is more width', (tester) async {
    final (:header, :board, :controls, :moves) = await _layOut(tester, const Size(744, 400));
    expect(board, const Rect.fromLTWH(0, 0, 400, 400));
    expect(header, const Rect.fromLTWH(424, 0, 320, 56));
    expect(moves, const Rect.fromLTRB(424, 56, 744, 352));
    expect(controls, const Rect.fromLTWH(424, 352, 320, 48));
  });

  testWidgets('gives the panel some of the spare width and centres the rest', (tester) async {
    final (:header, :board, controls: _, moves: _) = await _layOut(tester, const Size(1600, 800));
    expect(board.size, const Size(800, 800));
    expect(header.width, 420);
    expect(board.left, closeTo(1600 - header.right, 1));
  });

  testWidgets('gives up some of the board to keep room for the rest', (tester) async {
    final below = await _layOut(tester, const Size(400, 500));
    expect(below.board, const Rect.fromLTWH(34, 56, 332, 332));
    expect(below.moves.height, 64);

    final beside = await _layOut(tester, const Size(700, 380));
    expect(beside.board.width, 356);
    expect(beside.header.width, 320);
  });

  testWidgets('keeps the same room for the moves when the controls are high', (tester) async {
    final low = await _layOut(tester, const Size(500, 600));
    final high = await _layOut(tester, const Size(500, 600), controls: 88, controlsHeight: 96);
    expect(high.moves.height, low.moves.height);
    expect(high.board.height, low.board.height - 40);
  });

  testWidgets('leaves the board alone when the controls have more to show', (tester) async {
    for (final room in const [Size(400, 800), Size(400, 500), Size(744, 400)]) {
      final before = await _layOut(tester, room);
      final after = await _layOut(tester, room, controls: 90);
      expect(after.board, before.board);
      expect(after.moves.height, before.moves.height - (90 - 48));
    }
  });

  testWidgets('gives the panel all the room if there are no controls', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(4000, 2000);
    addTearDown(tester.view.reset);
    const boardKey = Key('board');
    const movesKey = Key('moves');
    for (final (room, moves) in const [
      (Size(400, 800), Rect.fromLTRB(0, 456, 400, 800)),
      (Size(744, 400), Rect.fromLTRB(424, 56, 744, 400)),
    ]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Center(
            child: SizedBox.fromSize(
              size: room,
              child: const BoardLayout(
                header: SizedBox(height: 56),
                board: SizedBox.expand(key: boardKey),
                controlsHeight: 0,
                moves: SizedBox.expand(key: movesKey),
              ),
            ),
          ),
        ),
      );
      final origin = tester.getTopLeft(find.byType(BoardLayout));
      expect(tester.getSize(find.byKey(boardKey)), const Size(400, 400));
      expect(tester.getRect(find.byKey(movesKey)).shift(-origin), moves);
    }
  });

  testWidgets('gives up the moves first when it gets really small, and then the header', (
    tester,
  ) async {
    final withSomeMoves = await _layOut(tester, const Size(360, 370));
    expect(withSomeMoves.board.height, 240);
    expect(withSomeMoves.moves.height, 26);

    final withoutMoves = await _layOut(tester, const Size(360, 280));
    expect(withoutMoves.header.height, 56);
    expect(withoutMoves.board.height, 176);
    expect(withoutMoves.controls.height, 48);
    expect(withoutMoves.moves.height, 0);

    final withoutHeader = await _layOut(tester, const Size(360, 240));
    expect(withoutHeader.header.height, 0);
    expect(withoutHeader.board.height, 192);
    expect(withoutHeader.controls.height, 48);

    final withoutAnything = await _layOut(tester, const Size(200, 300));
    expect(withoutAnything.board, const Rect.fromLTWH(0, 0, 200, 200));
    expect(withoutAnything.header.height, 0);
    expect(withoutAnything.controls.height, 0);
  });

  testWidgets('keeps everything on the screen, however high the header is', (tester) async {
    for (final room in const [Size(400, 600), Size(800, 300), Size(700, 90), Size(300, 300)]) {
      for (final height in <double>[56, 200, 1000]) {
        final (:header, :board, :controls, :moves) = await _layOut(
          tester,
          room,
          header: height,
          controls: 100,
        );
        final window = Offset.zero & room;
        // What has no height is not visible, so it does not matter where it is.
        final visible = [header, board, controls, moves].where((rect) => !rect.isEmpty);
        for (final rect in visible) {
          expect(window.expandToInclude(rect), window, reason: '$rect in $room, header $height');
        }
        expect(controls.height, greaterThan(0));
        for (final other in [header, controls, moves]) {
          expect(board.overlaps(other), isFalse, reason: '$other in $room, header $height');
        }
      }
    }
  });
}
