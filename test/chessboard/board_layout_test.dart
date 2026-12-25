import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chessboard/board_layout.dart';

const _board = Key('board');
const _panel = Key('panel');

Future<(Rect, Rect)> _layOut(WidgetTester tester, Size room, {double panelHeight = 100}) async {
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: Center(
        child: SizedBox.fromSize(
          size: room,
          child: BoardLayout(
            board: const SizedBox.expand(key: _board),
            panel: SizedBox(key: _panel, width: double.infinity, height: panelHeight),
          ),
        ),
      ),
    ),
  );
  return (tester.getRect(find.byKey(_board)), tester.getRect(find.byKey(_panel)));
}

void main() {
  testWidgets('puts the panel below the board when there is more height', (tester) async {
    final (board, panel) = await _layOut(tester, const Size(400, 580));
    expect(board.size, const Size(400, 400));
    expect(panel.top, greaterThan(board.bottom));
    expect(panel.width, 400);
  });

  testWidgets('puts the panel beside the board when there is more width', (tester) async {
    final (board, panel) = await _layOut(tester, const Size(780, 400));
    expect(board.size, const Size(400, 400));
    expect(panel.left, greaterThan(board.right));
    expect(panel.top, board.top);
  });

  testWidgets('gives up some of the board to keep room for the panel', (tester) async {
    final (below, _) = await _layOut(tester, const Size(400, 500));
    expect(below.height, lessThan(400));
    expect(below.width, below.height);
    final (beside, panel) = await _layOut(tester, const Size(600, 400));
    expect(beside.width, lessThan(400));
    expect(panel.width, greaterThanOrEqualTo(300));
  });

  testWidgets('scrolls a panel that is too tall', (tester) async {
    for (final room in const [Size(400, 580), Size(780, 400)]) {
      final (before, _) = await _layOut(tester, room, panelHeight: 2000);
      await tester.drag(find.byKey(_panel), const Offset(0, -100), warnIfMissed: false);
      await tester.pump();
      expect(tester.getRect(find.byKey(_board)), before, reason: 'the board stays put');
      expect(tester.takeException(), isNull);
    }
  });
}
