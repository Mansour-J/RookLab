import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/features/board/board_controller.dart';

import '../../support/app.dart';
import '../../support/chess.dart';

extension on WidgetTester {
  Game get game => container().read(boardControllerProvider).game;

  Offset at(Square square, {Side bottom = Side.white}) {
    final board = getRect(find.byType(Chessboard));
    final size = board.width / 8;
    final (column, row) = bottom == Side.white
        ? (square.file, 7 - square.rank)
        : (7 - square.file, square.rank as int);
    return board.topLeft + Offset((column + 0.5) * size, (row + 0.5) * size);
  }

  Future<void> stroke(Square from, Square to, {int buttons = kPrimaryButton}) async {
    final gesture = await startGesture(
      at(from),
      kind: buttons == kPrimaryButton ? PointerDeviceKind.touch : PointerDeviceKind.mouse,
      buttons: buttons,
    );
    await gesture.moveTo(at(to));
    await gesture.up();
    await pumpAndSettle();
  }

  Set<Shape> get shapes => widget<Chessboard>(find.byType(Chessboard)).shapes;
}

void main() {
  testWidgets('a note and a judgement on a move', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.show(gameFrom(Chess.initial.fen, ['e2e4', 'e7e5']));
    await tester.chooseFromMenu('Write a note');
    await tester.enterText(find.byType(TextField).last, 'Takes\nthe centre');
    await tester.tapAndSettle(find.widgetWithText(ChoiceChip, '!?'));
    await tester.tapAndSettle(find.text('Save'));
    expect(tester.game.current.note, 'Takes the centre');
    expect(tester.game.moves.last.glyphs, [5]);
    expect(find.textContaining('Takes the centre'), findsOneWidget);

    await tester.chooseFromMenu('Write a note');
    await tester.enterText(find.byType(TextField).last, 'Not kept');
    await tester.tapAndSettle(find.text('Cancel'));
    expect(tester.game.current.note, 'Takes the centre');

    await tester.tapAndSettle(find.byTooltip('Undo'));
    expect(tester.game.current.note, isEmpty);
    expect(tester.game.moves.last.glyphs, isEmpty);
  });

  testWidgets('a note at the start has no judgement', (tester) async {
    await tester.startApp();
    await tester.chooseFromMenu('Write a note');
    expect(find.byType(ChoiceChip), findsNothing);
    await tester.enterText(find.byType(TextField).last, 'Hello');
    await tester.tapAndSettle(find.text('Save'));
    expect(tester.game.start.note, 'Hello');
  });

  testWidgets('drawing with a finger does not move the pieces', (tester) async {
    await tester.startApp();
    await tester.chooseFromMenu('Draw on the board');
    await tester.stroke(Square.e2, Square.e4);
    expect(tester.game.moves, isEmpty);
    expect(tester.game.current.drawings, [
      const PgnCommentShape(color: CommentShapeColor.green, from: Square.e2, to: Square.e4),
    ]);
    expect(tester.shapes.whereType<Arrow>(), hasLength(1));

    await tester.tapAndSettle(find.byTooltip('Red'));
    await tester.stroke(Square.d5, Square.d5);
    expect(tester.shapes.whereType<Circle>(), hasLength(1));
    await tester.stroke(Square.d5, Square.d5);
    expect(tester.shapes.whereType<Circle>(), isEmpty);

    await tester.tapAndSettle(find.byTooltip('Remove the drawings'));
    expect(tester.game.current.drawings, isEmpty);
    await tester.tapAndSettle(find.byTooltip('Stop drawing'));
    await tester.tapMoves(['e2e4']);
    expect(tester.game.moves, hasLength(1));
  });

  testWidgets('the right mouse button always draws', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    await tester.stroke(Square.g1, Square.f3, buttons: kSecondaryMouseButton);
    expect(tester.game.moves, isEmpty);
    expect(tester.game.current.drawings.single.toString(), 'Gg1f3');
    // They belong to this position only.
    await tester.tapMoves(['e2e4']);
    expect(tester.shapes.whereType<Arrow>(), isEmpty);
  });

  testWidgets('drawing works on a turned board', (tester) async {
    await tester.startApp();
    await tester.tapAndSettle(find.byTooltip('Flip board'));
    await tester.chooseFromMenu('Draw on the board');
    await tester.tapAt(tester.at(Square.a1, bottom: Side.black));
    await tester.pumpAndSettle();
    expect(tester.game.current.drawings.single.from, Square.a1);
  });

  group('a click on the board', () {
    /// An arrow and a circle, after 1. e4 e5.
    Future<void> showDrawings(WidgetTester tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.show(gameFrom(Chess.initial.fen, ['e2e4', 'e7e5']));
      await tester.stroke(Square.g1, Square.f3, buttons: kSecondaryMouseButton);
      await tester.stroke(Square.d5, Square.d5, buttons: kSecondaryMouseButton);
      expect(tester.game.current.drawings, hasLength(2));
    }

    Future<void> click(WidgetTester tester, Square square) async {
      await tester.tapAt(tester.at(square), kind: PointerDeviceKind.mouse);
      await tester.pumpAndSettle();
    }

    for (final (name, square) in [
      ('an empty square', Square.d5),
      ('a piece of the other side', Square.d7),
    ]) {
      testWidgets('on $name removes the drawings, and nothing else', (tester) async {
        await showDrawings(tester);
        tester
            .container()
            .read(boardControllerProvider.notifier)
            .annotate(note: 'Mine', glyphs: []);
        await tester.pumpAndSettle();
        await click(tester, square);
        expect(tester.shapes, isEmpty);
        expect(tester.game.current.note, 'Mine');
        expect(tester.game.moves, hasLength(2));
        await tester.tapAndSettle(find.byTooltip('Undo'));
        expect(tester.game.current.drawings, hasLength(2));
      });
    }

    testWidgets('without drawings is nothing to undo', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.tapMoves(['e2e4']);
      await click(tester, Square.d5);
      await tester.tapAndSettle(find.byTooltip('Undo'));
      expect(tester.game.moves, isEmpty);
    });

    testWidgets('keeps them when it chooses a piece or lets it go', (tester) async {
      await showDrawings(tester);
      await click(tester, Square.g1);
      expect(tester.game.current.drawings, hasLength(2));
      // This piece cannot go there.
      await click(tester, Square.g5);
      expect(tester.game.current.drawings, hasLength(2));
      await click(tester, Square.g1);
      await click(tester, Square.g1);
      expect(tester.game.current.drawings, hasLength(2));
      await click(tester, Square.g5);
      expect(tester.game.current.drawings, isEmpty);
    });

    testWidgets('keeps them when it moves', (tester) async {
      await showDrawings(tester);
      await tester.tapMoves(['g1f3']);
      expect(tester.game.moves, hasLength(3));
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(tester.game.current.drawings, hasLength(2));
    });

    testWidgets('keeps them when it was a drag, or came from the right button', (tester) async {
      await showDrawings(tester);
      await tester.stroke(Square.d5, Square.f5);
      expect(tester.game.current.drawings, hasLength(2));
      await tester.dragMove('b1b5');
      expect(tester.game.current.drawings, hasLength(2));
      await tester.stroke(Square.c5, Square.c5, buttons: kSecondaryMouseButton);
      expect(tester.game.current.drawings, hasLength(3));
    });

    testWidgets('draws while the pen is out', (tester) async {
      await showDrawings(tester);
      await tester.tapAndSettle(find.text('Draw on the board'));
      await click(tester, Square.c5);
      expect(tester.game.current.drawings, hasLength(3));
    });

    testWidgets('keeps them when it answers what a pawn becomes', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.show(gameFrom('7k/P7/8/8/8/8/8/K7 w - - 0 1', []));
      await tester.stroke(Square.d5, Square.d5, buttons: kSecondaryMouseButton);
      await tester.tapMoves(['a7a8']);
      // Beside the choices.
      await click(tester, Square.e4);
      expect(tester.game.moves, isEmpty);
      expect(tester.game.current.drawings, hasLength(1));
      await tester.tapMoves(['a7a8']);
      await click(tester, Square.a8);
      expect(tester.game.moves.single.san, startsWith('a8=Q'));
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(tester.game.current.drawings, hasLength(1));
    });
  });
}
