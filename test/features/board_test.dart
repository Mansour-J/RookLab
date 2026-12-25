import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/app.dart';
import 'package:rooklab/chess/game_line.dart';
import 'package:rooklab/features/board/board_controller.dart';

import '../support/app.dart';
import '../support/chess.dart';

const _start = 'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR';

/// Puts a game on the board, as if it had been played there.
Future<void> _show(WidgetTester tester, GameLine line) async {
  final container = ProviderScope.containerOf(tester.element(find.byType(RookLabApp)));
  container.read(boardControllerProvider.notifier).restore(line);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the starting position with White to move', (tester) async {
    await tester.startApp();
    expect(tester.piecesOnBoard, _start);
    expect(tester.orientation, Side.white);
    expect(find.text('White to move'), findsOneWidget);
    expect(find.textContaining('Last move'), findsNothing);
  });

  group('moves', () {
    testWidgets('can be made by tapping, for both sides', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['e2e4']);
      expect(find.text('Black to move'), findsOneWidget);
      expect(find.text('Last move: 1. e4'), findsOneWidget);

      await tester.tapMoves(['e7e5']);
      expect(tester.piecesOnBoard, 'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR');
      expect(find.text('White to move'), findsOneWidget);
      expect(find.text('Last move: 1… e5'), findsOneWidget);
    });

    testWidgets('can be made by dragging', (tester) async {
      await tester.startApp();
      await tester.dragMove('g1f3');
      expect(find.text('Last move: 1. Nf3'), findsOneWidget);
    });

    testWidgets('that are illegal are refused', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['e2e5', 'e7e5']);
      await tester.dragMove('b1d2');
      expect(tester.piecesOnBoard, _start);
      expect(find.text('White to move'), findsOneWidget);
    });

    testWidgets('land on the right square when Black is at the bottom', (tester) async {
      await tester.startApp();
      await tester.tap(find.text('Flip board'));
      await tester.pumpAndSettle();
      expect(tester.orientation, Side.black);

      await tester.tapMoves(['e2e4']);
      expect(find.text('Last move: 1. e4'), findsOneWidget);
    });

    for (final (how, uci) in [
      ('moving the king two squares', 'e1g1'),
      ('moving the king onto the rook', 'e1h1'),
    ]) {
      testWidgets('include castling, by $how', (tester) async {
        await tester.startApp();
        await _show(tester, lineFrom('4k3/8/8/8/8/8/8/R3K2R w KQ - 0 1'));
        await tester.tapMoves([uci]);
        expect(tester.piecesOnBoard, '4k3/8/8/8/8/8/8/R4RK1');
        expect(find.text('Last move: 1. O-O'), findsOneWidget);
      });
    }
  });

  group('a pawn that reaches the last rank', () {
    const position = '8/P3k3/8/8/8/8/8/4K3 w - - 0 1';

    testWidgets('becomes the piece that is picked', (tester) async {
      await tester.startApp();
      await _show(tester, lineFrom(position));
      await tester.tapMoves(['a7a8']);
      expect(find.text('White to move'), findsOneWidget, reason: 'nothing picked yet');

      // From the top: queen, knight, rook, bishop.
      await tester.tapAt(tester.centerOf(Square.a7));
      await tester.pumpAndSettle();
      expect(tester.piecesOnBoard, 'N7/4k3/8/8/8/8/8/4K3');
      expect(find.text('Last move: 1. a8=N'), findsOneWidget);
    });

    testWidgets('goes back if nothing is picked', (tester) async {
      await tester.startApp();
      await _show(tester, lineFrom(position));
      await tester.tapMoves(['a7a8']);
      await tester.tapAt(tester.centerOf(Square.h4));
      await tester.pumpAndSettle();
      expect(tester.piecesOnBoard, '8/P3k3/8/8/8/8/8/4K3');
      expect(find.text('White to move'), findsOneWidget);
    });
  });

  group('the status', () {
    testWidgets('reports a check', (tester) async {
      await tester.startApp();
      await _show(tester, GameLine().playAll(['e2e4', 'f7f6', 'd1h5']));
      expect(find.text('Black to move'), findsOneWidget);
      expect(find.text('Check'), findsOneWidget);
    });

    testWidgets('reports checkmate, after which the pieces no longer move', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
      expect(find.text('Black wins'), findsOneWidget);
      expect(find.text('Checkmate'), findsOneWidget);

      final mate = tester.piecesOnBoard;
      await tester.tapMoves(['a2a3']);
      await tester.dragMove('h4e1');
      expect(tester.piecesOnBoard, mate);
    });

    for (final (ending, line) in [
      ('Stalemate', lineFrom('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1')),
      (
        'Neither side has enough pieces left to give checkmate',
        lineFrom('4k3/8/8/8/8/8/8/4K3 w - - 0 1'),
      ),
      ('75 moves without a capture or a pawn move', lineFrom('4k3/8/8/8/8/8/8/R3K3 w - - 150 90')),
      (
        'The same position occurred five times',
        GameLine().playAll([for (var i = 0; i < 4; i++) ...knightsOutAndBack]),
      ),
    ]) {
      testWidgets('reports a draw: $ending', (tester) async {
        await tester.startApp();
        await _show(tester, line);
        expect(find.text('Draw'), findsOneWidget);
        expect(find.text(ending), findsOneWidget);
      });
    }

    testWidgets('mentions a draw that can be claimed, and the game goes on', (tester) async {
      await tester.startApp();
      await _show(tester, GameLine().playAll([...knightsOutAndBack, ...knightsOutAndBack]));
      expect(find.textContaining('a draw can be claimed'), findsOneWidget);
      await tester.tapMoves(['e2e4']);
      expect(find.text('Black to move'), findsOneWidget);
    });
  });

  group('a new game', () {
    testWidgets('can be started once a move has been made', (tester) async {
      await tester.startApp();
      final button = find.widgetWithText(OutlinedButton, 'New game');
      expect(tester.widget<OutlinedButton>(button).enabled, isFalse);

      await tester.tapMoves(['e2e4']);
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(tester.piecesOnBoard, _start);
      expect(find.text('White to move'), findsOneWidget);
    });

    testWidgets('can be undone', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['e2e4', 'c7c5']);
      await tester.tap(find.text('New game'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Last move: 1… c5'), findsOneWidget);
      expect(tester.piecesOnBoard, 'rnbqkbnr/pp1ppppp/8/2p5/4P3/8/PPPP1PPP/RNBQKBNR');
    });

    testWidgets('stops offering to undo it after a while', (tester) async {
      await tester.startApp();
      await tester.tapMoves(['e2e4']);
      await tester.tap(find.text('New game'));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('Undo'), findsNothing);
    });

    testWidgets('keeps the board the way it was turned', (tester) async {
      await tester.startApp();
      await tester.tap(find.text('Flip board'));
      await tester.pumpAndSettle();
      await tester.tapMoves(['e2e4']);
      await tester.tap(find.text('New game'));
      await tester.pumpAndSettle();
      expect(tester.orientation, Side.black);
    });
  });

  testWidgets('screen readers are told what is on the screen', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.startApp();
    expect(find.bySemanticsLabel('Chessboard. White to move'), findsOneWidget);
    await tester.tapMoves(['e2e4']);
    expect(find.bySemanticsLabel('Chessboard. Black to move'), findsOneWidget);
    // A live region is read out when its label changes, so both have to be on the same node.
    expect(
      tester.getSemantics(find.text('Black to move')),
      isSemantics(label: 'Black to move\nLast move: 1. e4', isLiveRegion: true),
    );
    semantics.dispose();
  });
}
