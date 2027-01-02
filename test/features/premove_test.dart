import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart' hide Move;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/game_switches.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/play_state.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/play.dart';

extension on WidgetTester {
  /// Starts a game in which moves can be planned. Maia will play the [answers].
  Future<void> startPlanning({
    Position from = Chess.initial,
    Side side = Side.white,
    TimeControl? timeControl,
    Size screen = Screens.phone,
    List<String> answers = const [],
  }) => startPlaying(
    from: from,
    side: side,
    timeControl: timeControl,
    screen: screen,
    answers: answers,
    switches: {premovesProvider: true},
  );

  /// Like [tapMoves], but no time passes.
  Future<void> plan(String uci) async {
    final NormalMove(:from, :to) = NormalMove.fromUci(uci);
    await tapAt(centerOf(from));
    await tapAt(centerOf(to));
    await pump();
  }

  /// Like [typeMove], but no time passes.
  Future<void> type(String text) async {
    testTextInput.enterText(text);
    await testTextInput.receiveAction(TextInputAction.done);
    await pump();
  }

  /// Gives everybody time to play whatever they want.
  Future<void> letTimePass() async {
    await pump(const Duration(seconds: 1));
    await pumpAndSettle();
  }
}

void main() {
  testWidgets('a planned move follows that of the opponent at once', (tester) async {
    await tester.startPlanning(answers: ['e7e5', 'b8c6']);
    await tester.tapMoves(['e2e4']);
    await tester.tapMoves(['g1f3']);
    expect(find.text('Planned: ♞g1–f3'), findsOneWidget);
    expect(find.text('Maia 1500 is thinking'), findsOneWidget);
    // Nobody has to look at the board for that.
    expect(
      find.bySemanticsLabel(RegExp('^e4. Planned: knight from g1 to f3. Maia 1500 is thinking')),
      findsOneWidget,
    );
    expect(tester.moves, 'e4');
    await tester.waitFor('e4 e5');
    expect(find.textContaining('not legal'), findsNothing);
    await tester.waitFor('e4 e5 Nf3');
    expect(find.textContaining('Planned'), findsNothing);
    // Only one was planned.
    await tester.waitFor('e4 e5 Nf3 Nc6');
    await tester.letTimePass();
    expect(tester.moves, 'e4 e5 Nf3 Nc6');
    expect(find.text('Your move'), findsOneWidget);
  });

  testWidgets('nothing can be planned unless the user wants that', (tester) async {
    await tester.startPlaying(answers: ['e7e5']);
    await tester.tapMoves(['e2e4', 'g1f3']);
    expect(tester.game.premove, isNull);
    await tester.letTimePass();
    expect(tester.moves, 'e4 e5');
    // The knight that was touched meanwhile was not chosen.
    await tester.tapAt(tester.centerOf(Square.f3));
    await tester.pumpAndSettle();
    expect(tester.moves, 'e4 e5');
  });

  testWidgets('a planned move that has become illegal is not played', (tester) async {
    await tester.startPlanning(answers: ['e7e5', 'b8c6']);
    await tester.tapMoves(['e2e4', 'e4e5']);
    expect(find.text('Planned: e4–e5'), findsOneWidget);
    await tester.letTimePass();
    expect(tester.moves, 'e4 e5');
    expect(find.text('Your move. The planned one is not legal now'), findsOneWidget);
    await tester.tapMoves(['g1f3']);
    expect(find.textContaining('not legal'), findsNothing);
    await tester.letTimePass();
    expect(tester.moves, 'e4 e5 Nf3 Nc6');
    expect(find.text('Your move'), findsOneWidget);
  });

  testWidgets('a planned move is lost with its piece', (tester) async {
    await tester.startPlanning(
      from: positionFrom('4k3/8/3p4/4N3/8/8/8/4K3 b - - 0 1'),
      answers: ['d6e5'],
    );
    await tester.tapMoves(['e5g6']);
    expect(find.text('Planned: ♞e5–g6'), findsOneWidget);
    await tester.letTimePass();
    expect(tester.moves, 'dxe5');
    expect(find.textContaining('not legal'), findsOneWidget);
  });

  testWidgets('a planned move can take back, castle, and make a queen', (tester) async {
    for (final (fen, answer, plan, line) in const [
      ('4k3/8/8/3p4/4P3/3P4/8/4K3 b - - 0 1', 'd5e4', 'd3e4', 'dxe4 dxe4'),
      ('4k3/p7/8/8/8/8/8/4K2R b K - 0 1', 'a7a6', 'e1g1', 'a6 O-O'),
      ('8/P6k/8/8/8/8/8/4K3 b - - 0 1', 'h7g7', 'a7a8', 'Kg7 a8=Q'),
    ]) {
      await tester.startPlanning(from: positionFrom(fen), answers: [answer]);
      await tester.tapMoves([plan]);
      await tester.waitFor(line);
      await tester.stopPlaying();
    }
  });

  testWidgets('a planned move can be replaced and cancelled', (tester) async {
    await tester.startPlanning(answers: ['e7e5']);
    await tester.plan('e2e4');
    await tester.plan('g1f3');
    await tester.plan('d2d4');
    expect(find.text('Planned: d2–d4'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pump();
    expect(tester.game.premove, isNull);

    await tester.plan('d2d4');
    expect(tester.game.premove, move('d2d4'));
    // An empty square.
    await tester.tapAt(tester.centerOf(Square.h5));
    await tester.pump();
    expect(tester.game.premove, isNull);
    expect(find.text('Maia 1500 is thinking'), findsOneWidget);
    await tester.letTimePass();
    expect(tester.moves, 'e4 e5');
  });

  testWidgets('it can still be cancelled when the opponent has just moved', (tester) async {
    for (final button in [find.text('Cancel'), find.byTooltip('Back')]) {
      await tester.startPlanning(timeControl: const TimeControl(3, 0), answers: ['e7e5']);
      await tester.tapMoves(['e2e4', 'g1f3']);
      await tester.waitFor('e4 e5');
      await tester.tap(button);
      // From now on it takes time to think.
      await tester.pump(const Duration(seconds: 5));
      expect(tester.moves, 'e4 e5');
      expect(tester.play.timeLeft(Side.white), const Duration(minutes: 2, seconds: 55));
      await tester.stopPlaying();
    }
  });

  testWidgets('whoever looks away does not play', (tester) async {
    Future<void> planAnd(Future<void> Function() act, String line) async {
      await tester.startPlanning(answers: ['e7e5', 'b8c6']);
      await tester.playAndWait(['e2e4']);
      await tester.plan('g1f3');
      await tester.plan('f1c4');
      expect(tester.game.premove, move('f1c4'));
      await act();
      expect(tester.game.premove, isNull);
      await tester.letTimePass();
      expect(tester.moves, line);
      await tester.stopPlaying();
    }

    await planAnd(() => tester.tapAndSettle(find.byTooltip('Back')), 'e4 e5 Nf3 Nc6');
    await planAnd(() => tester.tapAndSettle(find.byTooltip('Take back')), 'e4 e5');
    // The opponent thinks again.
    await planAnd(() async {
      maia.moves.add('g8f6');
      await tester.openScreen('Settings');
      await tester.openScreen('Play');
    }, 'e4 e5 Nf3 Nf6');
    await planAnd(() async {
      maia.moves.add('g8f6');
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
    }, 'e4 e5 Nf3 Nf6');
  });

  testWidgets('a pause of the coach drops it, and nothing can be planned until it is over', (
    tester,
  ) async {
    await tester.startPlaying(
      from: beforeBlunder,
      answers: ['e8f7'],
      switches: {premovesProvider: true, pauseAtBlundersProvider: true},
    );
    await tester.judge('cp 20', best: 'g1f3');
    await tester.tapMoves(['h5f7', 'd2d4']);
    expect(tester.game.premove, move('d2d4'));
    await tester.judge('cp 900', best: 'e8f7');
    await tester.letTimePass();
    expect((tester.game.isPaused, tester.game.premove), (true, null));
    await tester.plan('d2d4');
    expect(tester.game.premove, isNull);

    await tester.tap(find.byTooltip('Play on'));
    await tester.pump();
    await tester.plan('d2d4');
    expect(tester.game.premove, move('d2d4'));
    await tester.waitFor('Qxf7+ Kxf7 d4');
    await tester.stopPlaying();
  });

  testWidgets('nothing follows when the game is over', (tester) async {
    await tester.startPlanning(answers: ['e7e5', 'd8h4']);
    await tester.playAndWait(['f2f3']);
    await tester.tapMoves(['g2g4', 'a2a3']);
    await tester.letTimePass();
    expect(tester.moves, 'f3 e5 g4 Qh4#');
    expect(find.text('You lost'), findsOneWidget);
    expect(tester.game.premove, isNull);
  });

  testWidgets('nothing follows when the opponent has stopped working', (tester) async {
    await tester.startPlanning();
    maia.isBroken = true;
    await tester.tapMoves(['e2e4']);
    expect(tester.game.hasFailed, isTrue);
    expect(tester.takeException(), isStateError);
    await tester.tapMoves(['d2d4']);
    expect(tester.game.premove, isNull);
    maia.isBroken = false;
    await tester.tapAndSettle(find.text('Try again'));
    await tester.letTimePass();
    expect(tester.game.line.moves, hasLength(2));
  });

  testWidgets('it takes no time on the clock', (tester) async {
    await tester.startPlanning(timeControl: const TimeControl(1, 2), answers: ['e7e5', 'b8c6']);
    await tester.tapMoves(['e2e4', 'g1f3']);
    final before = tester.game.times.last.white;
    await tester.waitFor('e4 e5 Nf3');
    expect(tester.game.times.last.white, before + const Duration(seconds: 2));
    await tester.stopPlaying();
  });

  testWidgets('a piece in the hand stays there when the opponent moves', (tester) async {
    await tester.startPlanning(answers: ['e7e5']);
    await tester.tapMoves(['e2e4']);
    final pointer = await tester.startGesture(tester.centerOf(Square.g1));
    await tester.pump();
    await pointer.moveTo(tester.centerOf(Square.h3));
    await tester.waitFor('e4 e5');
    await pointer.moveTo(tester.centerOf(Square.f3));
    await tester.pump();
    await pointer.up();
    expect(tester.moves, 'e4 e5 Nf3');
    await tester.letTimePass();
  });

  testWidgets('a piece that was only chosen stays chosen', (tester) async {
    await tester.startPlanning(answers: ['e7e5']);
    await tester.tapMoves(['e2e4']);
    await tester.tapAt(tester.centerOf(Square.g1));
    await tester.waitFor('e4 e5');
    await tester.tapAt(tester.centerOf(Square.f3));
    expect(tester.moves, 'e4 e5 Nf3');
    await tester.letTimePass();
  });

  testWidgets('a piece in the hand is gone when it is taken', (tester) async {
    await tester.startPlanning(
      from: positionFrom('4k3/8/3p4/4N3/8/8/8/4K3 b - - 0 1'),
      answers: ['d6e5'],
    );
    final pointer = await tester.startGesture(tester.centerOf(Square.e5));
    await tester.pump();
    await pointer.moveTo(tester.centerOf(Square.g6));
    await tester.waitFor('dxe5');
    await pointer.up();
    await tester.pump();
    expect(tester.game.premove, isNull);
    await tester.tapMoves(['e1e2']);
    expect(tester.moves, 'dxe5 Ke2');
    await tester.letTimePass();
  });

  testWidgets('it can be typed', (tester) async {
    await tester.startPlanning(screen: Screens.desktop, answers: ['d7d5', 'd8d5', 'd5d8']);
    await tester.type('e4');
    // There is nothing to take there yet.
    await tester.type('exd5');
    expect(find.text('Planned: e4–d5'), findsOneWidget);
    await tester.waitFor('e4 d5 exd5');
    await tester.type('Ke7');
    expect(tester.game.premove, isNull);
    expect(find.textContaining('Ke7'), findsWidgets);
    await tester.waitFor('e4 d5 exd5 Qxd5');
    await tester.type('Nc3');
    // Also from an earlier position in which the opponent had to move.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pump();
    expect(find.text('This is an earlier position'), findsOneWidget);
    await tester.type('Nf3');
    expect(find.text('Planned: ♞g1–f3'), findsOneWidget);
    await tester.waitFor('e4 d5 exd5 Qxd5 Nc3 Qd8 Nf3');
    await tester.letTimePass();
  }, variant: windows);

  testWidgets('it can be planned before the first move of the opponent', (tester) async {
    await tester.startPlanning(side: Side.black, answers: ['e2e4', 'g1f3']);
    await tester.dragMove('e7e5');
    expect(find.text('Planned: e7–e5'), findsOneWidget);
    await tester.waitFor('e4 e5');
    await tester.letTimePass();
  });

  testWidgets('a finger that is a moment too late still moves the piece', (tester) async {
    await tester.startPlanning(answers: ['e7e5']);
    await tester.playAndWait(['e2e4']);
    // The board on the screen may not know yet that the opponent has moved.
    tester.play.premove(move('e4e5'));
    expect(tester.moves, 'e4 e5');
    tester.play.premove(null);
    expect(tester.moves, 'e4 e5');
    tester.play.premove(move('g1f3'));
    expect(tester.moves, 'e4 e5 Nf3');
    await tester.letTimePass();
  });

  testWidgets('no other board knows about it', (tester) async {
    await tester.startApp();
    await tester.choose(premovesProvider, true);
    for (final location in ['/board', '/training/puzzles']) {
      await tester.openAt(location);
      final board = tester.widget<Chessboard>(find.byType(Chessboard));
      expect(board.settings.enablePremoves, isFalse, reason: location);
    }
    await tester.openBoard();
    // Black is to move after the first.
    await tester.tapMoves(['e2e4', 'g1f3', 'e7e5']);
    expect(tester.piecesOnBoard, 'rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/RNBQKBNR');
  });

  test('a move that waits is not stored', () {
    const setup = GameSetup(opponent: MaiaOpponent(1500), side: Side.black, timeControl: null);
    final state = PlayState(setup: setup, game: gameFrom(kInitialFEN), times: const []);
    expect(writePlay(state.withPremove(move('e7e5'))), writePlay(state));
  });
}
