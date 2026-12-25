import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_layout.dart';

typedef _Rects = ({Rect? header, Rect board, Rect? controls, Rect? moves});

Future<_Rects> _layOut(WidgetTester tester, Size room, {double headerHeight = 56}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = const Size(4000, 2000);
  addTearDown(tester.view.reset);
  const header = Key('header'),
      board = Key('board'),
      controls = Key('controls'),
      moves = Key('moves');
  await tester.pumpWidget(
    MaterialApp(
      home: Center(
        child: SizedBox.fromSize(
          size: room,
          child: BoardLayout(
            header: SizedBox(key: header, height: headerHeight),
            board: const SizedBox.expand(key: board),
            controls: const SizedBox(key: controls, height: 48),
            moves: const SizedBox.expand(key: moves),
          ),
        ),
      ),
    ),
  );
  expect(tester.takeException(), isNull);
  final origin = tester.getTopLeft(find.byType(BoardLayout));
  Rect? rectOf(Key key) {
    final finder = find.byKey(key);
    return finder.evaluate().isEmpty ? null : tester.getRect(finder).shift(-origin);
  }

  return (
    header: rectOf(header),
    board: rectOf(board)!,
    controls: rectOf(controls),
    moves: rectOf(moves),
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
    expect(header!.width, 420);
    expect(board.left, closeTo(1600 - header.right, 1));
  });

  testWidgets('gives up some of the board to keep room for the rest', (tester) async {
    final below = await _layOut(tester, const Size(400, 500));
    expect(below.board.height, 340);
    expect(below.board.width, 340);
    expect(below.board.center.dx, 200);
    expect(below.moves!.height, 56);

    final beside = await _layOut(tester, const Size(700, 380));
    expect(beside.board.width, 356);
    expect(beside.header!.width, 320);
  });

  testWidgets('leaves everything on the screen when the header is high', (tester) async {
    for (final room in const [Size(400, 600), Size(800, 300)]) {
      final (:header, :board, :controls, :moves) = await _layOut(tester, room, headerHeight: 500);
      for (final rect in [header!, board, controls!, moves!]) {
        expect((Offset.zero & room).expandToInclude(rect), Offset.zero & room);
      }
      expect(header.height, lessThan(500));
      expect(moves.height, greaterThanOrEqualTo(56));
    }
  });

  testWidgets('shows only the board in a very small window', (tester) async {
    final (:header, :board, :controls, :moves) = await _layOut(tester, const Size(300, 200));
    expect(board, const Rect.fromLTWH(50, 0, 200, 200));
    expect((header, controls, moves), (null, null, null));
  });
}
