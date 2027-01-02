import 'package:dartchess/dartchess.dart' show Side, Square;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/game_switches.dart';
import 'package:rooklab/features/play/help.dart';

import '../support/app.dart';
import '../support/games.dart';
import '../support/play.dart';

void main() {
  final question = find.text('Do you want to play on from here?');
  final yes = find.widgetWithText(FilledButton, 'Play on from here');

  Future<void> goBack(WidgetTester tester, int times) async {
    for (var i = 0; i < times; i++) {
      await tester.tapAndSettle(find.byTooltip('Back'));
    }
  }

  testWidgets('another move in an earlier position asks what it costs', (tester) async {
    await tester.startPlaying(
      timeControl: const TimeControl(3, 2),
      answers: ['e7e5', 'b8c6', 'f8c5'],
    );
    await tester.playAndWait(['e2e4', 'g1f3', 'f1c4']);
    final times = tester.game.times;
    await goBack(tester, 4);
    expect(find.text('Move to play on from here'), findsOneWidget);
    expect(find.text('Back to the game'), findsOneWidget);
    // Nobody has to look at the button to know where they are.
    expect(
      find.bySemanticsLabel('This is an earlier position. Move to play on from here'),
      findsOneWidget,
    );
    await tester.tapMoves(['f2f4']);
    expect(question, findsOneWidget);
    expect(
      find.text('The game loses everything from 2. ♞f3 on. The clocks go back too.'),
      findsOneWidget,
    );
    await tester.tapAndSettle(find.text('Cancel'));
    expect(tester.moves, 'e4 e5 Nf3 Nc6 Bc4 Bc5');

    await tester.tapMoves(['f2f4']);
    maia.moves.add('e5f4');
    await tester.tapAndSettle(yes);
    await tester.letOpponentMove();
    expect(tester.moves, 'e4 e5 f4 exf4');
    expect(tester.game.game.isAtEnd, isTrue);
    // As before the move that is gone, and with what the new one adds.
    expect(tester.game.times.take(3), times.take(3));
    expect(tester.game.times[3].white, times[2].white + const Duration(seconds: 2));
    expect(tester.game.times, hasLength(5));
    await tester.stopPlaying();
  });

  testWidgets('what it says has enough room, also with large text', (tester) async {
    await tester.startPlaying(answers: ['e7e5']);
    await tester.playAndWait(['e2e4']);
    await goBack(tester, 1);
    final message = find.text('This is an earlier position');
    final button = find.widgetWithText(TextButton, 'Back to the game');
    expect(tester.getRect(button).left, greaterThan(tester.getRect(message).right));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(tester.getRect(button).top, greaterThanOrEqualTo(tester.getRect(message).bottom));
    expect(tester.getSize(message).height, lessThan(100), reason: 'at most two lines');
    await tester.stopPlaying();
  });

  testWidgets('it works from the first move on, with either side', (tester) async {
    for (final (side, first, other, line) in const [
      (Side.white, 'e2e4', 'd2d4', 'd4 d5'),
      (Side.black, 'e7e5', 'c7c5', 'e4 c5 Nf3'),
    ]) {
      await tester.startPlaying(side: side, answers: side == Side.black ? ['e2e4'] : []);
      if (side == Side.black) await tester.letOpponentMove();
      await tester.playAndWait([first]);
      await goBack(tester, 2);
      maia.moves.add(side == Side.white ? 'd7d5' : 'g1f3');
      await tester.tapMoves([other]);
      await tester.tapAndSettle(yes);
      await tester.letOpponentMove();
      expect(tester.moves, line);
    }
  });

  testWidgets('nobody moves for the opponent', (tester) async {
    await tester.startPlaying(answers: ['e7e5']);
    await tester.playAndWait(['e2e4']);
    await goBack(tester, 1);
    expect(find.text('This is an earlier position'), findsOneWidget);
    expect(find.text('Move to play on from here'), findsNothing);
    await tester.tapMoves(['d7d5']);
    expect(question, findsNothing);
    expect(tester.moves, 'e4 e5');
  });

  testWidgets('the question can be switched off', (tester) async {
    await tester.startPlaying(answers: ['e7e5', 'c7c5'], switches: {asksToPlayOnProvider: false});
    await tester.playAndWait(['e2e4']);
    await goBack(tester, 2);
    await tester.tapMoves(['c2c4']);
    expect(question, findsNothing);
    await tester.letOpponentMove();
    expect(tester.moves, 'c4 c5');
  });

  testWidgets('the opponent may move while the user is asked', (tester) async {
    await tester.startPlaying(answers: ['e7e5', 'b8c6', 'd7d5']);
    await tester.playAndWait(['e2e4']);
    // Nobody waits for the answer.
    await tester.tapAt(tester.centerOf(Square.g2));
    await tester.tapAt(tester.centerOf(Square.g4));
    await tester.pump();
    await tester.tap(find.byTooltip('Back'));
    await tester.pump();
    await tester.tapAt(tester.centerOf(Square.d2));
    await tester.tapAt(tester.centerOf(Square.d4));
    await tester.pump();
    expect(question, findsOneWidget);
    await tester.waitFor('e4 e5 g4 Nc6');
    await tester.tapAndSettle(yes);
    await tester.letOpponentMove();
    expect(tester.moves, 'e4 e5 d4 d5');
  });

  testWidgets('a game without help cannot go back', (tester) async {
    await tester.startPlaying(hasHelp: false, answers: ['e7e5', 'b8c6']);
    await tester.playAndWait(['e2e4', 'g1f3']);
    await goBack(tester, 2);
    expect(find.text('This is an earlier position'), findsOneWidget);
    await tester.tapMoves(['d2d4']);
    expect(question, findsNothing);
    expect(tester.moves, 'e4 e5 Nf3 Nc6');
  });

  testWidgets('it is no way around a pause of the coach', (tester) async {
    await tester.startPlaying(
      from: beforeBlunder,
      switches: {pauseAtBlundersProvider: true, asksToPlayOnProvider: false},
    );
    await tester.judge('cp 20', best: 'g1f3');
    await tester.tapMoves(['h5f7']);
    await tester.judge('cp 900', best: 'e8f7');
    await tester.letOpponentMove();
    // Both ways to the position before the move.
    await tester.tapAndSettle(find.byTooltip('Show the best move'));
    await tester.tapMoves(['g1f3']);
    expect(tester.moves, 'Qxf7+');
    await tester.tapAndSettle(find.byTooltip('Show your move'));
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();
    expect(find.text('This is an earlier position'), findsOneWidget);
    await tester.tapMoves(['g1f3']);
    expect((tester.moves, tester.game.isPaused), ('Qxf7+', true));
  });

  testWidgets('there is nothing to stop at when the move is gone', (tester) async {
    await tester.startPlaying(
      from: beforeBlunder,
      answers: ['g8f6'],
      switches: {pauseAtBlundersProvider: true},
    );
    await tester.judge('cp 20', best: 'g1f3');
    await tester.tapMoves(['h5f7']);
    await goBack(tester, 1);
    await tester.tapMoves(['g1f3']);
    expect(question, findsOneWidget);
    // The coach has only just seen the blunder.
    await tester.judge('cp 900', best: 'e8f7');
    await tester.letOpponentMove();
    expect(tester.game.isPaused, isTrue);
    await tester.tapAndSettle(yes);
    await tester.letOpponentMove();
    expect((tester.moves, tester.game.isPaused), ('Nf3 Nf6', false));
    // What it knows about the position before is still there. Now it looks at the new one.
    expect(tester.questions, 3);
  });

  testWidgets('it is too late when the game is over', (tester) async {
    await tester.startPlaying(timeControl: const TimeControl(1, 0), answers: ['e7e5']);
    await tester.playAndWait(['e2e4']);
    await goBack(tester, 2);
    await tester.tapMoves(['d2d4']);
    expect(question, findsOneWidget);
    await tester.pump(const Duration(seconds: 61));
    await tester.tapAndSettle(yes);
    expect(tester.moves, 'e4 e5');
    expect(find.text('You lost'), findsOneWidget);
    tester.play.look((game) => game.toStart());
    await tester.pumpAndSettle();
    await tester.tapMoves(['d2d4']);
    expect(question, findsNothing);
    expect(tester.library.state.single.moves, 2);
  });

  testWidgets('it is a way out when the opponent has stopped working', (tester) async {
    await tester.startPlaying(answers: ['e7e5']);
    await tester.playAndWait(['e2e4']);
    maia.isBroken = true;
    await tester.playAndWait(['d2d4']);
    expect(tester.game.hasFailed, isTrue);
    expect(tester.takeException(), isStateError);
    maia.isBroken = false;
    maia.moves.add('b8c6');
    await goBack(tester, 1);
    await tester.tapMoves(['g1f3']);
    await tester.tapAndSettle(yes);
    await tester.letOpponentMove();
    expect(tester.moves, 'e4 e5 Nf3 Nc6');
  });

  testWidgets('it works with the keyboard alone', (tester) async {
    await tester.startPlaying(screen: Screens.desktop, answers: ['e7e5', 'c7c5']);
    await tester.typeMove('e4');
    await tester.letOpponentMove();
    await tester.pressKey(LogicalKeyboardKey.home);
    await tester.typeMove('c4');
    expect(question, findsOneWidget);
    await tester.tapAndSettle(yes);
    await tester.letOpponentMove();
    expect(tester.moves, 'c4 c5');
    // Where it is not their turn, people mean the game itself.
    await tester.pressKey(LogicalKeyboardKey.arrowLeft);
    await tester.typeMove('Nc3');
    expect(question, findsNothing);
    expect(tester.moves, startsWith('c4 c5 Nc3'));
    await tester.letOpponentMove();
  }, variant: windows);
}
