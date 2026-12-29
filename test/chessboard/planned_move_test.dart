import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chessboard/board_view.dart';

import '../support/app.dart';

/// Black wants to play this next, while White thinks.
const _planned = NormalMove(from: Square.e7, to: Square.e5);

void main() {
  /// Shows a board on which Black plans, and returns what they planned last.
  Future<Move? Function()> pumpBoard(
    WidgetTester tester, {
    required Side orientation,
    required Side? facing,
    Move? premove,
  }) async {
    Move? planned = premove;
    await tester.startApp();
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: tester.container(),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Center(
            child: SizedBox.square(
              dimension: 400,
              child: BoardView(
                position: Chess.initial,
                semanticLabel: 'The board',
                orientation: orientation,
                facing: facing,
                premove: premove,
                arrow: premove,
                onPremove: (move) => planned = move,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return () => planned;
  }

  Chessboard board(WidgetTester tester) => tester.widget(find.byType(Chessboard));

  testWidgets('a planned move is on its squares, whoever sits below', (tester) async {
    for (final orientation in Side.values) {
      for (final facing in [null, ...Side.values]) {
        await pumpBoard(tester, orientation: orientation, facing: facing, premove: _planned);
        final Chessboard(:controller, :shapes, orientation: shown) = board(tester);
        final reason = '$orientation is below, and the pieces face $facing';
        expect(shown, orientation, reason: reason);
        expect(controller.premove, _planned, reason: reason);
        // ignore: invalid_use_of_internal_member
        expect(controller.highlightNotifier.premove, _planned, reason: reason);
        final arrow = shapes.single as Arrow;
        expect((arrow.orig, arrow.dest), (_planned.from, _planned.to), reason: reason);
      }
    }
  });

  testWidgets('a move can be planned, whoever the pieces turn to', (tester) async {
    for (final orientation in Side.values) {
      for (final facing in [null, ...Side.values]) {
        final reason = '$orientation is below, and the pieces face $facing';
        final planned = await pumpBoard(tester, orientation: orientation, facing: facing);
        await tester.tapMoves(['e7e5']);
        expect(planned(), _planned, reason: reason);
        // White is to move, and its pieces cannot be touched here.
        await tester.tapMoves(['e2e4']);
        expect(
          planned(),
          isNot(const NormalMove(from: Square.e2, to: Square.e4)),
          reason: reason,
        );
      }
    }
  });
}
