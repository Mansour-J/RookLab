import 'package:chessground/chessground.dart' show DragPiecePainter, DragSquareTargetPainter;
import 'package:dartchess/dartchess.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';

import '../../support/app.dart';
import '../../support/chess.dart';

const _start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR';

/// Whether the button with this tooltip can be pressed.
bool _isEnabled(WidgetTester tester, String tooltip) =>
    tester.widget<IconButton>(find.widgetWithIcon(IconButton, _icons[tooltip]!)).onPressed != null;

const _icons = {
  'Undo': Icons.undo,
  'Redo': Icons.redo,
  'To the start': Icons.first_page,
  'Previous move': Icons.chevron_left,
  'Next move': Icons.chevron_right,
  'To the end': Icons.last_page,
};

/// chessground does not export this widget.
final _promotionChoice = find.byWidgetPredicate((w) => '${w.runtimeType}' == 'PromotionSelector');

void main() {
  testWidgets('shows the starting position with White to move', (tester) async {
    await tester.startApp();
    expect(tester.piecesOnBoard, _start);
    expect(tester.orientation, Side.white);
    expect(find.text('White to move'), findsOneWidget);
    expect(find.text('The moves will appear here'), findsOneWidget);
    for (final button in _icons.keys) {
      expect(_isEnabled(tester, button), isFalse, reason: button);
    }
  });

  group('moves', () {
    testWidgets('can be made by tapping, for both sides', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['e2e4']);
      expect(find.text('Black to move'), findsOneWidget);
      expect(tester.currentMove, 'e4');

      await tester.tapMoves(['e7e5']);
      expect(tester.piecesOnBoard, 'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR');
      expect(find.text('White to move'), findsOneWidget);
      expect(tester.currentMove, 'e5');
    });

    testWidgets('can be made by dragging', (tester) async {
      await tester.startApp();
      await tester.dragMove('g1f3');
      expect(tester.currentMove, '♞f3');
    });

    for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
      testWidgets('keep the piece under the pointer on a $name', (tester) async {
        await tester.startApp(screen: screen);
        final gesture = await tester.startGesture(
          tester.centerOf(Square.g1),
          kind: PointerDeviceKind.mouse,
        );
        await tester.pump();
        await gesture.moveTo(tester.centerOf(Square.f3));
        await tester.pump();

        // Where it is drawn in the window, beside the navigation or not.
        (T, Offset Function(Offset)) painter<T extends CustomPainter>() {
          final paint = find.byWidgetPredicate((it) => it is CustomPaint && it.painter is T);
          return (
            tester.widget<CustomPaint>(paint).painter! as T,
            tester.renderObject<RenderBox>(paint).localToGlobal,
          );
        }

        final (piece, pieceInWindow) = painter<DragPiecePainter>();
        expect(
          pieceInWindow(piece.positionNotifier.value),
          offsetMoreOrLessEquals(tester.centerOf(Square.f3)),
        );
        final (target, targetInWindow) = painter<DragSquareTargetPainter>();
        expect(
          targetInWindow(target.positionNotifier.value!) +
              Offset(target.squareSize / 2, target.squareSize / 2),
          offsetMoreOrLessEquals(tester.centerOf(Square.f3)),
        );

        await gesture.up();
        await tester.pumpAndSettle();
        expect(tester.currentMove, '♞f3');
      });
    }

    testWidgets('that are illegal are refused', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['e2e5', 'e7e5']);
      await tester.dragMove('b1d2');
      expect(tester.piecesOnBoard, _start);
      expect(find.text('White to move'), findsOneWidget);
    });

    testWidgets('land on the right square when Black is at the bottom', (tester) async {
      await tester.startApp();
      await tester.tapAndSettle(find.byTooltip('Flip board'));
      expect(tester.orientation, Side.black);
      await tester.tapMoves(['e2e4']);
      expect(tester.currentMove, 'e4');
    });

    for (final (how, uci) in [
      ('moving the king two squares', 'e1g1'),
      ('moving the king onto the rook', 'e1h1'),
    ]) {
      testWidgets('include castling, by $how', (tester) async {
        await tester.startApp();
        await tester.show(gameFrom('4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1'));
        await tester.tapMoves([uci]);
        expect(tester.piecesOnBoard, '4k3/8/8/8/8/8/8/R4RK1');
        expect(tester.currentMove, 'O-O');
      });
    }
  });

  group('a pawn that reaches the last rank', () {
    final game = gameFrom('8/P2k4/8/8/8/8/8/4K3 b - - 0 1', ['d7e7']);
    const position = '8/P3k3/8/8/8/8/8/4K3';

    testWidgets('becomes the piece that is picked', (tester) async {
      await tester.startApp();
      await tester.show(game);
      await tester.tapMoves(['a7a8']);
      expect(find.text('White to move'), findsOneWidget, reason: 'nothing picked yet');

      // From the top: queen, knight, rook, bishop.
      await tester.tapAt(tester.centerOf(Square.a7));
      await tester.pumpAndSettle();
      expect(tester.piecesOnBoard, 'N7/4k3/8/8/8/8/8/4K3');
      expect(tester.currentMove, 'a8=♞');
    });

    testWidgets('goes back if nothing is picked', (tester) async {
      await tester.startApp();
      await tester.show(game);
      await tester.tapMoves(['a7a8']);
      await tester.tapAt(tester.centerOf(Square.h4));
      await tester.pumpAndSettle();
      expect(tester.piecesOnBoard, position);
      expect(find.text('White to move'), findsOneWidget);
    });

    testWidgets('is no longer asked about once the board shows something else', (tester) async {
      await tester.startApp();
      await tester.show(game);
      await tester.tapMoves(['a7a8']);
      expect(_promotionChoice, findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Previous move'));
      expect(_promotionChoice, findsNothing);
      await tester.tapAndSettle(find.byTooltip('Next move'));
      expect(_promotionChoice, findsNothing);
      expect(tester.piecesOnBoard, position);
    });
  });

  testWidgets('a selected piece is forgotten when the board shows something else', (tester) async {
    await tester.startApp();
    await tester.tapMoves(['e2e4', 'e7e5']);
    await tester.tapAt(tester.centerOf(Square.g1));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.byTooltip('Previous move'));
    await tester.tapAndSettle(find.byTooltip('Next move'));
    // This would be a move if the knight were still selected.
    await tester.tapAt(tester.centerOf(Square.f3));
    await tester.pumpAndSettle();
    expect(tester.currentMove, 'e5');
    // And the next piece can be moved at once.
    await tester.tapMoves(['f1c4']);
    expect(tester.currentMove, '♝c4');
  });

  testWidgets('steps through the game', (tester) async {
    await tester.startApp();
    await tester.tapMoves(['e2e4', 'e7e5', 'g1f3']);
    expect(_isEnabled(tester, 'Next move'), isFalse);
    expect(_isEnabled(tester, 'To the end'), isFalse);

    await tester.tapAndSettle(find.byTooltip('Previous move'));
    expect(tester.currentMove, 'e5');
    expect(tester.piecesOnBoard, 'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR');
    await tester.tapAndSettle(find.byTooltip('To the start'));
    expect(tester.currentMove, isNull);
    expect(tester.piecesOnBoard, _start);
    expect(_isEnabled(tester, 'Previous move'), isFalse);
    expect(_isEnabled(tester, 'To the start'), isFalse);

    await tester.tapAndSettle(find.byTooltip('Next move'));
    expect(tester.currentMove, 'e4');
    await tester.tapAndSettle(find.byTooltip('To the end'));
    expect(tester.currentMove, '♞f3');
  });

  testWidgets('changes can be undone and redone', (tester) async {
    await tester.startApp();
    await tester.tapMoves(['e2e4', 'c7c5']);
    await tester.tapAndSettle(find.byTooltip('Undo'));
    expect(find.text('c5'), findsNothing);
    expect(tester.currentMove, 'e4');
    await tester.tapAndSettle(find.byTooltip('Redo'));
    expect(tester.currentMove, 'c5');
    expect(_isEnabled(tester, 'Redo'), isFalse);
  });

  group('the menu', () {
    testWidgets('starts a new game, which can be undone', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['e2e4']);
      await tester.chooseFromMenu('New game');
      expect(tester.piecesOnBoard, _start);
      expect(find.text('The moves will appear here'), findsOneWidget);

      await tester.tapAndSettle(find.byTooltip('Undo'));
      expect(tester.currentMove, 'e4');
    });

    testWidgets('deletes a move and what follows', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['e2e4', 'e7e5', 'g1f3']);
      await tester.tapAndSettle(find.text('e5'));
      await tester.chooseFromMenu('Delete from this move on');
      expect(tester.currentMove, 'e4');
      expect(find.text('e5'), findsNothing);
      expect(find.text('♞f3'), findsNothing);
    });

    testWidgets('makes a variation the main line', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['e2e4']);
      await tester.tapAndSettle(find.byTooltip('Previous move'));
      await tester.tapMoves(['d2d4']);
      expect(tester.currentMove, '1. d4');
      await tester.chooseFromMenu('Make this the main line');
      expect(tester.currentMove, 'd4');
      expect(find.text('1. e4'), findsOneWidget);
    });

    testWidgets('offers only what can be done', (tester) async {
      await tester.startApp();
      await tester.tapAndSettle(find.byTooltip('More'));
      final items = find.byType(MenuItemButton);
      expect(tester.widgetList<MenuItemButton>(items).every((it) => it.enabled), isTrue);
      expect(items, findsNWidgets(14));
      // One between each two groups, and none for the one that is empty.
      expect(find.byType(Divider), findsNWidgets(4));
      const later = ['New game', 'Analyse this game', 'Delete from this move on'];
      for (final label in later) {
        expect(find.widgetWithText(MenuItemButton, label), findsNothing);
      }
      await tester.tapAndSettle(find.byTooltip('More'));

      await tester.tapMoves(['e2e4']);
      await tester.tapAndSettle(find.byTooltip('More'));
      for (final label in later) {
        expect(find.widgetWithText(MenuItemButton, label), findsOneWidget);
      }
      expect(find.text('Make this the main line'), findsNothing);
      expect(items, findsNWidgets(17));
    });
  });

  group('the status', () {
    testWidgets('reports a check', (tester) async {
      await tester.startApp();
      await tester.show(Game().playAll(['e2e4', 'f7f6', 'd1h5']));
      expect(find.text('Black to move'), findsOneWidget);
      expect(find.text('Check'), findsOneWidget);
    });

    testWidgets('reports checkmate, after which the pieces no longer move', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
      expect(find.text('Black wins'), findsOneWidget);
      expect(find.text('Checkmate'), findsOneWidget);
      expect(find.text('0–1'), findsOneWidget);

      final mate = tester.piecesOnBoard;
      await tester.tapMoves(['a2a3']);
      await tester.dragMove('h4e1');
      expect(tester.piecesOnBoard, mate);

      // Earlier in the game they do.
      await tester.tapAndSettle(find.byTooltip('Previous move'));
      await tester.tapMoves(['b8c6']);
      expect(tester.currentMove, '2… ♞c6');
    });

    for (final (ending, explanation, game) in [
      ('Stalemate', 'not in check', gameFrom('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1')),
      ('Insufficient material', 'enough pieces', gameFrom('4k3/8/8/8/8/8/8/4K3 w - - 0 1')),
      ('75-move rule', '75 moves', gameFrom('4k3/8/8/8/8/8/8/R3K3 w - - 150 90')),
      (
        'Fivefold repetition',
        'five times',
        Game().playAll([for (var i = 0; i < 4; i++) ...knightsOutAndBack]),
      ),
    ]) {
      testWidgets('reports a draw by "$ending", and explains it', (tester) async {
        await tester.startApp();
        await tester.show(game);
        expect(find.text('Draw'), findsOneWidget);
        await tester.tap(find.text(ending));
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.textContaining(explanation), findsOneWidget);
        await tester.pumpAndSettle(const Duration(seconds: 10));
        expect(find.textContaining(explanation), findsNothing);
      });
    }

    testWidgets('mentions a draw that can be claimed, and the game goes on', (tester) async {
      await tester.startApp();
      await tester.show(Game().playAll([...knightsOutAndBack, ...knightsOutAndBack]));
      expect(find.text('Threefold repetition'), findsOneWidget);
      await tester.tapMoves(['e2e4']);
      expect(find.text('Black to move'), findsOneWidget);
    });
  });

  testWidgets('screen readers are told what is on the screen', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.startApp();
    expect(
      find.bySemanticsLabel(
        RegExp(r'^Chessboard\. White to move\. White: king e1, .*knights b1 g1'),
      ),
      findsOneWidget,
    );

    // A live region is read out when its label changes.
    void expectNews(String label) => expect(
      tester.getSemantics(find.bySemanticsLabel(label)),
      isSemantics(label: label, isLiveRegion: true),
    );
    expectNews('White to move');
    await tester.tapMoves(['g1f3']);
    expect(
      find.bySemanticsLabel(
        RegExp(r'^Chessboard\. Black to move\. White: king e1, .*knights b1 f3'),
      ),
      findsOneWidget,
    );
    expectNews('knight f3. Black to move');

    await tester.show(Game().playAll(['f2f3', 'e7e5', 'g2g4', 'd8h4']));
    expectNews('queen h4, checkmate. Black wins');
    await tester.show(gameFrom('4k3/8/8/8/8/8/8/4R1K1 b - - 0 1'));
    expectNews('Black to move. Check');
    await tester.show(gameFrom('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1'));
    expectNews('Draw. Stalemate. The player to move has no legal move and is not in check');
    semantics.dispose();
  });
}
