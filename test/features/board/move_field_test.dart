import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/board/board_controls.dart';

import '../../support/app.dart';
import '../../support/chess.dart';

final _field = find.byType(TextField);

String _textIn(WidgetTester tester) => tester.widget<TextField>(_field).controller!.text;

void main() {
  group('with a keyboard', () {
    testWidgets('moves can be typed one after the other', variant: desktops, (tester) async {
      await tester.startApp(screen: Screens.desktop);
      for (final (text, move) in [('e4', 'e4'), ('E5', 'e5'), ('g1f3', 'Nf3'), ('nc6', 'Nc6')]) {
        await tester.typeMove(text);
        expect(tester.currentMove, move);
        expect(_textIn(tester), isEmpty);
      }
      await tester.typeMove('');
      expect(tester.currentMove, 'Nc6');
    });

    testWidgets('typing goes on after a click, a dialog, or a visit elsewhere', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      await tester.startApp(screen: Screens.desktop);
      await tester.tapMoves(['e2e4']);
      await tester.typeMove('e5');
      expect(tester.currentMove, 'e5');

      await tester.tapAndSettle(find.byTooltip('Previous move (←)'));
      await tester.typeMove('c5');
      expect(tester.currentMove, '1… c5');

      await tester.chooseFromMenu('Load a game or position');
      await tester.tapAndSettle(find.text('Cancel'));
      await tester.typeMove('Nf3');
      expect(tester.currentMove, '2. Nf3');

      await tester.tapAndSettle(find.text('Settings'));
      await tester.tapAndSettle(find.text('Board'));
      await tester.typeMove('d6');
      expect(tester.currentMove, 'd6');
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('keys work on the board while nothing is typed', variant: desktops, (tester) async {
      final command = defaultTargetPlatform == TargetPlatform.macOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      await tester.startApp(screen: Screens.desktop);
      await tester.typeMove('e4');
      await tester.typeMove('e5');
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(tester.currentMove, 'e4');
      await tester.pressKey(LogicalKeyboardKey.keyZ, [command]);
      expect(find.text('e5'), findsNothing);

      tester.testTextInput.enterText('Nf');
      await tester.pumpAndSettle();
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      await tester.pressKey(LogicalKeyboardKey.keyZ, [command]);
      expect(tester.currentMove, 'e4');
    });

    testWidgets('Escape clears what was typed', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      await tester.startApp(screen: Screens.desktop);
      await tester.typeMove('e5');
      expect(find.textContaining('not a legal move'), findsOneWidget);
      await tester.pressKey(LogicalKeyboardKey.escape);
      expect(_textIn(tester), isEmpty);
      expect(find.textContaining('not a legal move'), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('on a phone', () {
    testWidgets('the field comes from the menu, and takes the place of the buttons', (
      tester,
    ) async {
      await tester.startApp();
      expect(_field, findsNothing);
      await tester.chooseFromMenu('Type a move');
      expect(_field, findsOneWidget);
      expect(find.byType(BoardControls), findsNothing);
      expect(tester.testTextInput.isVisible, isTrue);

      await tester.typeMove('e4');
      await tester.typeMove('e5');
      expect(tester.currentMove, 'e5');

      await tester.tapAndSettle(find.byTooltip('Close'));
      expect(_field, findsNothing);
      expect(find.byType(BoardControls), findsOneWidget);
    });

    testWidgets('the field stays when the keyboard leaves little room', (tester) async {
      for (final (screen, keyboard) in [
        (Screens.phone, 320.0),
        (Screens.smallPhone, 280.0),
        (Screens.phoneSideways, 250.0),
        (const Size(640, 360), 240.0),
      ]) {
        await tester.startApp(screen: screen);
        await tester.chooseFromMenu('Type a move');
        tester.view.viewInsets = FakeViewPadding(bottom: keyboard * 2);
        await tester.pumpAndSettle();
        expect(tester.testTextInput.isVisible, isTrue, reason: '$screen');
        final field = tester.getRect(_field);
        expect(field.bottom, lessThanOrEqualTo(screen.height - keyboard), reason: '$screen');
        expect(_field.hitTestable(), findsOneWidget, reason: '$screen');
        await tester.typeMove('e4');
        expect(find.text('Black to move'), findsOneWidget);
        tester.view.resetViewInsets();
        await tester.pumpAndSettle();
      }
    });
  });

  testWidgets('explains why something is not played', (tester) async {
    await tester.startApp();
    await tester.chooseFromMenu('Type a move');
    await tester.show(gameFrom('4k3/P7/8/8/8/5N2/8/1N2K3 w - - 0 1'));
    for (final (text, problem) in [
      ('Nf5', 'Nf5 is not a legal move here.'),
      ('what?', 'what? is not a legal move here.'),
      ('Nd2', 'Which move: Nbd2, Nfd2?'),
      ('a8', 'Which move: a8=Q+, a8=R+, a8=B, a8=N?'),
    ]) {
      await tester.typeMove(text);
      expect(find.text(problem), findsOneWidget);
      expect(_textIn(tester), text, reason: 'it can be corrected');
      expect(tester.currentMove, isNull);

      tester.testTextInput.enterText('$text ');
      await tester.pumpAndSettle();
      expect(find.text(problem), findsNothing);
    }
    await tester.typeMove('a8n');
    expect(tester.currentMove, 'a8=N');

    await tester.show(gameFrom('7k/5Q2/6K1/8/8/8/8/8 b - - 0 1'));
    await tester.typeMove('Kh7');
    expect(find.text('The game is over.'), findsOneWidget);
  });

  testWidgets('plays nothing after a draw that ends the game, like the board', (tester) async {
    await tester.startApp();
    await tester.show(gameFrom('4k3/8/8/8/8/8/8/R3K3 w - - 150 90'));
    await tester.chooseFromMenu('Type a move');
    await tester.typeMove('Ra2');
    expect(find.text('The game is over.'), findsOneWidget);
    expect(tester.piecesOnBoard, '4k3/8/8/8/8/8/8/R3K3');
  });
}
