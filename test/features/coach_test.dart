import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/features/play/coach.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_setup.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/notation/score_tile.dart';
import 'package:rooklab/storage/setting.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/downloads.dart';
import '../support/games.dart';

const _maia = MaiaOpponent(1500);

/// The queen can take the pawn on f7, but then it is lost.
const _beforeBlunder = 'r1bqkbnr/pppp1ppp/2n5/4p2Q/4P3/8/PPPP1PPP/RNB1KBNR w KQkq - 2 3';

extension on WidgetTester {
  PlayController get play => container().read(playProvider.notifier);
  PlayState get game => container().read(playProvider)!;
  String get line => game.line.line;
  BoardView get board => widget(find.byType(BoardView));
  Score? get barScore => widget<EvaluationBar>(find.byType(EvaluationBar)).score;

  Future<void> choose(SettingProvider<bool> setting, {required bool isOn}) =>
      container().read(setting.notifier).select(isOn);

  /// Starts a game with the help that there is at first, besides what is turned [on] or [off]. The opponent
  /// plays [answers].
  Future<void> startGame({
    String? from,
    Side side = Side.white,
    TimeControl? timeControl,
    List<SettingProvider<bool>> on = const [],
    List<SettingProvider<bool>> off = const [],
    List<String> answers = const [],
    bool hasHelp = true,
    Size screen = Screens.phone,
  }) async {
    await startApp(screen: screen);
    maia.moves.addAll(answers);
    for (final setting in on) {
      await choose(setting, isOn: true);
    }
    for (final setting in off) {
      await choose(setting, isOn: false);
    }
    await openScreen('Play');
    play.start(
      GameSetup(opponent: _maia, side: side, timeControl: timeControl, hasHelp: hasHelp),
      userName: 'You',
      from: from == null ? Chess.initial : positionFrom(from),
    );
    await pumpAndSettle();
  }

  /// The engine says how good the position that it looks at is for the side to move, and how it would go
  /// on.
  Future<void> say(String score, String moves) async {
    engine
      ..report(14, ['$score pv $moves'])
      ..finish(moves.split(' ').first);
    await pumpAndSettle();
  }

  /// Gives the opponent the time that it always takes.
  Future<void> letOpponentMove() async {
    await pump(const Duration(milliseconds: 700));
    await pumpAndSettle();
  }

  /// Loses the queen.
  Future<void> blunder() async {
    await say('cp 20', 'g1f3 d7d6');
    await tapMoves(['h5f7']);
    await say('cp 900', 'e8f7 d2d4');
    // For the timer that keeps the opponent from answering at once.
    await letOpponentMove();
  }

  /// Stops the clock, because a test may not leave a timer behind.
  Future<void> endGame() async {
    play.close();
    await pumpAndSettle();
  }

  int get questions => engine.commands.where((command) => command.startsWith('go')).length;
}

void main() {
  group('the pause', () {
    testWidgets('comes at a blunder and says why, and the move can be taken back', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.startGame(from: _beforeBlunder);
      await tester.blunder();
      expect(find.text('3. ♛xf7+ is a blunder'), findsOneWidget);
      const reason = 'It costs the queen on f7: nobody can take back there.';
      expect(find.text(reason), findsOneWidget);
      expect(
        find.bySemanticsLabel('queen takes f7, check is a blunder. $reason The game is paused.'),
        findsOneWidget,
      );
      expect((tester.board.warning, tester.board.arrow), (move('e8f7'), null));
      expect(tester.board.onMove, isNull);

      // The opponent does not think, however long it takes.
      await tester.pump(const Duration(minutes: 1));
      expect(maia.ratings, isEmpty);
      expect(tester.line, 'Qxf7+');

      final asked = tester.questions;
      await tester.tapAndSettle(find.byTooltip('Take back'));
      expect((tester.line, tester.game.isPaused), ('', false));
      expect(tester.board.warning, isNull);
      expect(find.text('Your move'), findsOneWidget);
      // The engine has looked at this already, and it is the best move.
      await tester.tapMoves(['g1f3']);
      await tester.letOpponentMove();
      expect(tester.questions, asked + 1, reason: 'only the position after the answer is new');
      expect(tester.game.line.moves, hasLength(2));
      semantics.dispose();
    });

    testWidgets('lets the user play on', (tester) async {
      await tester.startGame(from: _beforeBlunder);
      maia.moves.add('e8f7');
      await tester.blunder();
      await tester.tapAndSettle(find.byTooltip('Play on'));
      expect(find.byTooltip('Play on'), findsNothing);
      await tester.letOpponentMove();
      expect(tester.line, 'Qxf7+ Kxf7');
      expect(tester.game.isPaused, isFalse);
      expect(find.text('Best: ♞f3 · Your move'), findsOneWidget);
    });

    testWidgets('is over at once, also for whoever taps twice', (tester) async {
      await tester.startGame(from: _beforeBlunder);
      maia.moves.add('e8f7');
      await tester.blunder();
      final place = tester.getCenter(find.byTooltip('Play on'));
      await tester.tapAt(place);
      await tester.pump();
      await tester.tapAt(place);
      await tester.letOpponentMove();
      expect(tester.line, 'Qxf7+ Kxf7');
    });

    testWidgets('shows the best move', (tester) async {
      await tester.startGame(from: _beforeBlunder, screen: Screens.desktop);
      await tester.blunder();
      final before = tester.piecesOnBoard;
      await tester.tapAndSettle(find.byTooltip('Show the best move'));
      expect(find.text('What was better?'), findsOneWidget);
      expect(
        find.text('The engine would have played ♞f3. You would still have been level.'),
        findsOneWidget,
      );
      expect((tester.board.arrow, tester.board.warning), (move('g1f3'), null));
      expect(tester.piecesOnBoard, isNot(before));
      // It is not the turn of the user, also if it looks like that.
      expect(tester.board.onMove, isNull);

      await tester.tapAndSettle(find.byTooltip('Show your move'));
      expect(tester.piecesOnBoard, before);
      expect((tester.board.arrow, tester.board.warning), (null, move('e8f7')));
      expect(tester.line, 'Qxf7+');

      await tester.tapAndSettle(find.byTooltip('Show the best move'));
      await tester.tapAndSettle(find.byTooltip('Play on'));
      expect(tester.game.game.isAtEnd, isTrue);
      await tester.letOpponentMove();
      expect(tester.game.line.moves, hasLength(2));
    });

    testWidgets('gets its answer although an exercise elsewhere waits for one too', (tester) async {
      // On a phone, nobody gets from an exercise to another page without closing it.
      await tester.startGame(from: _beforeBlunder, screen: Screens.desktop);
      tester.library.setSide(tester.addOperaGame(), Side.black);
      await tester.openAt('/training/games/mistakes');
      await tester.tapMoves(['b8c6']);
      expect(engine.position, endsWith('b8c6'));
      final asked = engine.commands.length;
      await tester.openScreen('Play');
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(engine.position, contains(_beforeBlunder.split(' ').first));
      expect(engine.commands.length - asked, lessThan(6), reason: 'they take turns');
      await tester.say('cp 30', 'h5e2');
      expect(tester.game.coach.found, isNotEmpty);
      // And now the exercise.
      expect(engine.position, endsWith('b8c6'));
      await tester.say('cp 900', 'f3b7');
      // It looks at the best move in the same way.
      expect(engine.position, endsWith('d8f6'));
      await tester.say('cp 0', 'f3f6');
      await tester.openAt('/training/games/mistakes');
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets('does not tell the best move to whoever only looks back', (tester) async {
      await tester.startGame(from: _beforeBlunder, screen: Screens.desktop);
      await tester.blunder();
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(find.text('This is an earlier position'), findsOneWidget);
      expect((tester.board.arrow, tester.board.warning), (null, null));
      expect(find.byTooltip('Play on'), findsOneWidget);
      await tester.tapAndSettle(find.text('Back to the game'));
      expect(find.text('3. ♛xf7+ is a blunder'), findsOneWidget);
      expect(tester.board.warning, move('e8f7'));
      // The keys also lead from the best move to that of the user, and back.
      await tester.tapAndSettle(find.byTooltip('Show the best move'));
      await tester.pressKey(LogicalKeyboardKey.arrowRight);
      expect(tester.board.warning, move('e8f7'));
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(tester.board.arrow, move('g1f3'));
    });

    testWidgets('does not come at an inaccuracy, and at a mistake only on request', (tester) async {
      await tester.startGame();
      maia.moves.addAll(['g8f6', 'f6g8', 'g8f6']);
      await tester.say('cp 30', 'e2e4');
      await tester.tapMoves(['a2a3']);
      await tester.say('cp 30', 'd7d5');
      await tester.letOpponentMove();
      expect(find.text('1. a3 is an inaccuracy'), findsOneWidget);
      expect(tester.line, 'a3 Nf6');

      await tester.say('cp 0', 'e2e4');
      await tester.tapMoves(['h2h3']);
      await tester.say('cp 120', 'd7d5');
      await tester.letOpponentMove();
      expect(find.text('2. h3 is a mistake'), findsOneWidget);
      expect(tester.line, 'a3 Nf6 h3 Ng8');

      await tester.choose(pauseAtMistakesProvider, isOn: true);
      await tester.say('cp -120', 'e2e4');
      await tester.tapMoves(['b2b3']);
      await tester.say('cp 250', 'd7d5');
      await tester.letOpponentMove();
      expect(tester.game.isPaused, isTrue);
      expect(find.text('3. b3 is a mistake'), findsOneWidget);
      // That is the switch that would have changed something.
      expect(find.text('Pause at mistakes too'), findsOneWidget);
      expect(find.text('Pause at blunders'), findsNothing);
    });

    testWidgets('comes when a win was missed', (tester) async {
      await tester.startGame();
      maia.moves.add('f7f6');
      await tester.say('cp 30', 'e2e4 e7e5');
      await tester.tapMoves(['e2e4']);
      await tester.letOpponentMove();
      await tester.say('cp 320', 'd2d4');
      await tester.tapMoves(['a2a3']);
      await tester.say('cp -150', 'd7d5');
      await tester.letOpponentMove();
      expect(find.text('2. a3 is a mistake'), findsOneWidget);
      expect(
        find.text(
          'The other side had just gone wrong. You were winning. Now you are better. '
          'The best answer is d5.',
        ),
        findsOneWidget,
      );
      expect(find.text('Pause at blunders'), findsOneWidget);
      expect(tester.line, 'e4 f6 a3');
    });

    testWidgets('does not come if there was no win, or if there still is', (tester) async {
      for (final (before, after) in [('cp 180', 'cp -40'), ('cp 800', 'cp -400')]) {
        await tester.startGame(answers: ['f7f6', 'g7g5']);
        await tester.say('cp 30', 'e2e4 e7e5');
        await tester.tapMoves(['e2e4']);
        await tester.letOpponentMove();
        await tester.say(before, 'd2d4');
        await tester.tapMoves(['a2a3']);
        await tester.say(after, 'd7d5');
        await tester.letOpponentMove();
        expect(find.text('2. a3 is a mistake'), findsOneWidget);
        expect(tester.line, 'e4 f6 a3 g5');
      }
    });

    testWidgets('comes when a mate was missed', (tester) async {
      await tester.startGame(from: '6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1');
      await tester.say('mate 1', 'd1d8');
      await tester.tapMoves(['d1d7']);
      await tester.say('cp -200', 'g8f8');
      await tester.letOpponentMove();
      expect(
        find.text('There was a mate in 1, and it is gone. You are better now.'),
        findsOneWidget,
      );
      await tester.tapAndSettle(find.byTooltip('Show the best move'));
      expect(find.text('♜d8# would have started a mate in 1. It is checkmate.'), findsOneWidget);
    });

    testWidgets('does not come at every move of a game that is lost anyway', (tester) async {
      await tester.startGame();
      maia.moves.addAll(['g8f6', 'f6g8', 'g8f6']);
      for (final (move, before, after) in [
        ('a2a3', 'cp -500', 'cp 800'),
        ('b2b3', 'cp -800', 'mate 6'),
        ('c2c3', 'mate -5', 'mate 3'),
      ]) {
        await tester.say(before, 'e2e4');
        await tester.tapMoves([move]);
        await tester.say(after, 'd7d5');
        await tester.letOpponentMove();
        expect(tester.game.isPaused, isFalse, reason: move);
      }
      expect(tester.game.line.moves, hasLength(6));
    });

    testWidgets('stops the clock, and taking back gives the time back', (tester) async {
      await tester.startGame(timeControl: const TimeControl(10, 0));
      maia.moves.addAll(['e7e5', 'd7d5']);
      await tester.say('cp 30', 'e2e4 e7e5');
      await tester.tapMoves(['e2e4']);
      await tester.letOpponentMove();
      final atFirst = tester.play.timeLeft(Side.white);
      await tester.say('cp 30', 'g1f3');
      await tester.pump(const Duration(seconds: 20));
      await tester.tapMoves(['g2g4']);
      await tester.say('cp 300', 'd7d5');
      await tester.letOpponentMove();
      expect(tester.game.isPaused, isTrue);

      List<Duration> times() => [for (final side in Side.values) tester.play.timeLeft(side)];
      final before = times();
      await tester.pump(const Duration(minutes: 11));
      expect(times(), before);
      expect(find.text('9:40'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Play on'));
      expect(tester.play.timeLeft(Side.white), before.first);
      await tester.letOpponentMove();
      expect(tester.line, 'e4 e5 g4 d5');
      await tester.pump(const Duration(seconds: 3));
      expect(tester.play.timeLeft(Side.white), lessThan(before.first));

      await tester.tapAndSettle(find.byTooltip('Take back'));
      expect(tester.line, 'e4 e5');
      final left = tester.play.timeLeft(Side.white);
      expect(atFirst - left, lessThan(const Duration(seconds: 1)));
      await tester.endGame();
    });

    testWidgets('waits while the user is elsewhere', (tester) async {
      await tester.startGame(from: _beforeBlunder, timeControl: const TimeControl(3, 0));
      await tester.blunder();
      await tester.openScreen('Settings');
      await tester.pump(const Duration(minutes: 5));
      await tester.openScreen('Play');
      await tester.letOpponentMove();
      expect(find.text('3. ♛xf7+ is a blunder'), findsOneWidget);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
        await tester.pump(const Duration(minutes: 5));
      }
      await tester.pumpAndSettle();
      expect((tester.line, tester.game.isPaused), ('Qxf7+', true));
      await tester.endGame();
    });

    testWidgets('comes when the user returns, if they left before', (tester) async {
      await tester.startGame(from: _beforeBlunder);
      await tester.say('cp 20', 'g1f3 d7d6');
      await tester.tapMoves(['h5f7']);
      engine.report(3, ['cp 0 pv a7a6']);
      await tester.openScreen('Settings');
      await tester.openScreen('Play');
      // What it was interrupted at does not count.
      expect(tester.game.review, isNull);
      await tester.say('cp 900', 'e8f7 d2d4');
      await tester.letOpponentMove();
      expect(tester.board.warning, move('e8f7'));
    });

    testWidgets('shows the move to whoever looked back meanwhile', (tester) async {
      await tester.startGame(from: _beforeBlunder);
      await tester.say('cp 20', 'g1f3 d7d6');
      await tester.tapMoves(['h5f7']);
      await tester.tapAndSettle(find.byTooltip('Back'));
      await tester.say('cp 900', 'e8f7 d2d4');
      await tester.letOpponentMove();
      expect(tester.game.game.isAtEnd, isTrue);
      expect(tester.board.warning, move('e8f7'));
    });

    testWidgets('does not come for a move that was taken back in time', (tester) async {
      await tester.startGame(from: _beforeBlunder);
      await tester.say('cp 20', 'g1f3 d7d6');
      await tester.tapMoves(['h5f7']);
      engine.report(3, ['cp 0 pv e8f7']);
      await tester.tapAndSettle(find.byTooltip('Take back'));
      await tester.letOpponentMove();
      expect((tester.line, tester.game.isPaused), ('', false));
      // Whoever plays it again gets the whole truth.
      await tester.tapMoves(['h5f7']);
      await tester.say('cp 900', 'e8f7 d2d4');
      await tester.letOpponentMove();
      expect((tester.line, tester.game.isPaused), ('Qxf7+', true));
    });

    testWidgets('does not come after the end, if time runs out before', (tester) async {
      await tester.startGame(from: _beforeBlunder, timeControl: const TimeControl(1, 0));
      await tester.say('cp 20', 'g1f3 d7d6');
      await tester.tapMoves(['h5f7']);
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(find.text('You won!'), findsOneWidget);
      await tester.say('cp 900', 'e8f7 d2d4');
      expect(find.text('You won!'), findsOneWidget);
      expect(tester.game.isPaused, isFalse);
    });

    testWidgets('comes back when the app starts again', (tester) async {
      await tester.startGame(from: _beforeBlunder);
      await tester.blunder();
      await tester.startApp();
      await tester.openScreen('Play');
      expect(find.text('Maia 1500 is thinking'), findsOneWidget);
      await tester.blunderIsFoundAgain();
      expect(find.text('3. ♛xf7+ is a blunder'), findsOneWidget);
      expect(maia.ratings, isEmpty);
    });

    testWidgets('ends with the game', (tester) async {
      await tester.startGame(from: _beforeBlunder);
      await tester.blunder();
      await tester.tapAndSettle(find.byTooltip('Show the best move'));
      await tester.chooseFromMenu('Resign');
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Resign'));
      expect(find.text('You lost'), findsOneWidget);
      expect(find.byTooltip('Play on'), findsNothing);
      expect((tester.board.arrow, tester.board.warning), (null, null));
      expect(tester.game.game.isAtEnd, isTrue);
      tester.play
        ..playOn()
        ..show(PauseStep.best);
      await tester.pumpAndSettle();
      expect(find.text('You lost'), findsOneWidget);

      await tester.startGame(from: _beforeBlunder);
      await tester.blunder();
      // There is only one move, so nobody has to confirm it.
      await tester.chooseFromMenu('New game');
      expect(find.byType(PlaySetup), findsOneWidget);
    });

    testWidgets('can be turned off right there', (tester) async {
      await tester.startGame(from: _beforeBlunder);
      maia.moves.addAll(['e8f7', 'g8f6']);
      await tester.blunder();
      await tester.tapAndSettle(find.byType(Switch));
      expect(tester.container().read(pauseAtBlundersProvider), isFalse);
      // This one still waits for an answer.
      expect(tester.game.isPaused, isTrue);
      await tester.tapAndSettle(find.byTooltip('Play on'));
      await tester.letOpponentMove();
      await tester.say('cp -100', 'g1f3');
      await tester.tapMoves(['f1a6']);
      await tester.say('cp 900', 'b7a6');
      await tester.letOpponentMove();
      expect(tester.line, 'Qxf7+ Kxf7 Ba6 Nf6');
    });

    testWidgets('is said to whoever types a move', (tester) async {
      await tester.startGame(from: _beforeBlunder, screen: Screens.desktop);
      await tester.blunder();
      await tester.typeMove('Nf3');
      expect(find.text('The game is paused.'), findsOneWidget);
      expect(tester.line, 'Qxf7+');
    }, variant: windows);

    testWidgets('is on the first tab of a phone, wherever the user was', (tester) async {
      for (final screen in [Screens.phone, Screens.smallPhone]) {
        await tester.startGame(from: _beforeBlunder, screen: screen);
        await tester.tapAndSettle(find.widgetWithText(Tab, 'Moves'));
        expect(find.text('Your move'), findsNothing);
        await tester.blunder();
        expect(find.byTooltip('Play on').hitTestable(), findsOneWidget);
        expect(find.text('3. ♛xf7+ is a blunder').hitTestable(), findsOneWidget);
        await tester.endGame();
      }
    });

    testWidgets('comes without comments too, but nothing else is said then', (tester) async {
      await tester.startGame(from: _beforeBlunder, off: [playFeedbackProvider]);
      maia.moves.addAll(['e8f7', 'g8f6']);
      await tester.blunder();
      expect(find.text('3. ♛xf7+ is a blunder'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Play on'));
      await tester.letOpponentMove();
      expect(find.text('Your move'), findsOneWidget);
      expect(find.textContaining('blunder'), findsNothing);
      await tester.say('cp -900', 'g1f3');
      await tester.tapMoves(['g1f3']);
      await tester.letOpponentMove();
      expect(find.textContaining('best move'), findsNothing);
      expect(tester.game.line.moves, hasLength(4));
    });

    testWidgets('shows castling as it is on the board', (tester) async {
      await tester.startGame(from: 'r3k2r/8/8/8/8/8/6q1/4K2R w Kkq - 0 1');
      await tester.say('cp 0', 'h1h8');
      await tester.tapMoves(['h1f1']);
      await tester.say('cp 900', 'e8a8');
      await tester.letOpponentMove();
      expect(tester.board.warning, move('e8c8'));
    });
  });

  group('without the engine', () {
    testWidgets('a game begins and goes on, and nobody asks for a download', (tester) async {
      await tester.startApp(downloads: FakeDownloads({Download.maia}));
      await tester.choose(playFeedbackProvider, isOn: false);
      await tester.openScreen('Play');
      await tester.tapAndSettle(find.text('White'));
      await tester.tapAndSettle(startGameButton);
      expect(find.byType(AlertDialog), findsNothing);
      await tester.tapMoves(['f2f3']);
      await tester.letOpponentMove();
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.game.line.moves, hasLength(2));
    });

    testWidgets('it is asked for before a game that needs it', (tester) async {
      await tester.startApp(downloads: FakeDownloads({Download.maia}));
      await tester.choose(playFeedbackProvider, isOn: false);
      await tester.openScreen('Play');
      final start = startGameButton;
      for (final setting in [
        pauseAtMistakesProvider,
        explainMovesProvider,
        judgeOpponentProvider,
        playEvaluationBarProvider,
      ]) {
        await tester.choose(setting, isOn: true);
        await tester.tapAndSettle(start);
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tapAndSettle(find.text('Not now'));
        expect(tester.container().read(playProvider), isNull);
        await tester.choose(setting, isOn: false);
      }
      // Without help, nothing of this matters.
      await tester.choose(playFeedbackProvider, isOn: true);
      await tester.choose(withoutHelpProvider, isOn: true);
      await tester.tapAndSettle(start);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.game.setup.hasHelp, isFalse);
      await tester.letOpponentMove();
    });

    testWidgets('the game goes on when it dies while it judges a move', (tester) async {
      await tester.startGame(from: _beforeBlunder, on: [playEvaluationBarProvider]);
      await tester.say('cp 20', 'g1f3');
      await tester.tapMoves(['h5f7']);
      engine.die();
      await tester.letOpponentMove();
      expect(tester.game.line.moves, hasLength(2));
      expect(tester.game.hasFailed, isFalse);
    });

    testWidgets('the page with the switches offers it', (tester) async {
      final downloads = FakeDownloads();
      await tester.startApp(downloads: downloads);
      await tester.openAt('/play/options');
      final missing = find.text('This needs Stockfish, which is not downloaded yet.');
      expect(missing, findsOneWidget);
      await tester.tapAndSettle(find.text('Download'));
      await tester.tapAndSettle(
        find.descendant(of: find.byType(AlertDialog), matching: find.text('Download')),
      );
      downloads.finish(Download.stockfish);
      await tester.pumpAndSettle();
      expect(missing, findsNothing);
    });
  });

  testWidgets('the page with the switches only shows what matters', (tester) async {
    await tester.startApp();
    await tester.openAt('/play/options');
    for (final (first, second) in [
      ('Pause at blunders', 'Pause at mistakes too'),
      ('Evaluation bar', 'Evaluation as a number'),
    ]) {
      final wasShown = find.text(second).evaluate().isNotEmpty;
      await tester.tapAndSettle(find.text(first));
      expect(find.text(second), wasShown ? findsNothing : findsOneWidget);
    }
    // The menu of a game leads there as well.
    await tester.startGame();
    await tester.chooseFromMenu('While you play');
    await tester.tapAndSettle(find.text('Explain every move'));
    await tester.tapAndSettle(find.byType(BackButton));
    expect(find.text('Maia 1500'), findsOneWidget);
    expect(tester.container().read(explainMovesProvider), isTrue);
  });

  group('explanations', () {
    testWidgets('are for the moves of both sides', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.startGame(
        on: [explainMovesProvider],
        off: [playFeedbackProvider, pauseAtBlundersProvider],
      );
      maia.moves.addAll(['d7d5', 'd8d5', 'c8h3']);
      await tester.say('cp 30', 'e2e4 e7e5');
      await tester.tapMoves(['e2e4']);
      await tester.letOpponentMove();
      expect(find.text('1. e4 is the best move'), findsOneWidget);
      expect(find.text('1… d5'), findsNothing, reason: 'there is nothing to say about it');

      await tester.say('cp 60', 'e4d5 d8d5');
      await tester.tapMoves(['e4d5']);
      await tester.letOpponentMove();
      expect(find.text('It takes the pawn on d5.'), findsNWidgets(2));
      expect(find.text('2… ♛xd5'), findsOneWidget);
      expect(find.bySemanticsLabel('queen takes d5. It takes the pawn on d5.'), findsOneWidget);

      // How to make use of it is up to the user.
      await tester.say('cp 60', 'b1c3');
      await tester.tapMoves(['a2a3']);
      await tester.say('cp 100', 'd5e5');
      await tester.letOpponentMove();
      expect(find.text('3. a3 is a mistake'), findsOneWidget);
      expect(find.text('It allows the check ♛e5+.'), findsOneWidget);
      expect(find.bySemanticsLabel('It allows the check queen e5, check.'), findsOneWidget);
      expect(find.text('3… ♝h3'), findsNothing);

      // A hint matters more.
      await tester.say('cp 800', 'g2h3');
      await tester.tapAndSettle(find.byTooltip('Hint'));
      expect(find.text('It allows the check ♛e5+.'), findsNothing);
      semantics.dispose();
    });

    testWidgets('say what changed where no rule can tell why', (tester) async {
      await tester.startGame(on: [explainMovesProvider], off: [pauseAtBlundersProvider]);
      await tester.say('cp 120', 'e2e4');
      await tester.tapMoves(['a2a3']);
      await tester.say('cp 0', 'e7e5');
      await tester.letOpponentMove();
      expect(
        find.text('You were better. Now you are level. The best answer is e5.'),
        findsOneWidget,
      );
    });
  });

  group('the moves of the opponent', () {
    testWidgets('are judged, also the first', (tester) async {
      await tester.startGame(
        side: Side.black,
        on: [judgeOpponentProvider],
        answers: ['g2g4', 'a2a4'],
      );
      await tester.letOpponentMove();
      await tester.say('cp 60', 'd7d5');
      expect(find.textContaining('inaccuracy'), findsNothing);
      // The position before it comes second, because the user may be quick.
      expect(engine.position, isNot(contains('moves')));
      await tester.say('cp 30', 'e2e4');
      expect(find.text('1. g4 is an inaccuracy'), findsOneWidget);

      // From now on, both are known.
      await tester.tapMoves(['d7d5']);
      await tester.letOpponentMove();
      expect(find.text('1… d5 is the best move'), findsOneWidget);
      expect(find.text('1. g4 is an inaccuracy'), findsNothing);
      await tester.say('cp 300', 'c8g4');
      expect(find.text('2. a4 is a blunder'), findsOneWidget);
      expect(tester.questions, 3);
    });

    testWidgets('are judged by a quick user too', (tester) async {
      await tester.startGame(
        side: Side.black,
        on: [judgeOpponentProvider],
        answers: ['g2g4', 'a2a4'],
      );
      await tester.letOpponentMove();
      await tester.say('cp 60', 'd7d5');
      // The engine is still busy with the position before that.
      engine.report(2, ['cp 0 pv e2e4']);
      await tester.tapMoves(['d7d5']);
      await tester.letOpponentMove();
      await tester.say('cp 300', 'c8g4');
      expect(find.text('2. a4 is a blunder'), findsOneWidget);
    });
  });

  group('the evaluation', () {
    testWidgets('is a bar, with a number if the user wants one', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.startGame(on: [playEvaluationBarProvider]);
      maia.moves.addAll(['e7e5', 'g8f6']);
      expect(tester.barScore, isNull);
      await tester.say('cp 30', 'e2e4 e7e5');
      expect(tester.barScore, const PawnScore(30));
      await tester.tapMoves(['e2e4']);
      await tester.letOpponentMove();
      // The engine has not looked at this yet, so it stays as it was.
      expect(tester.barScore, const PawnScore(30));
      await tester.say('cp 150', 'g1f3');
      expect(tester.barScore, const PawnScore(150));
      expect(find.bySemanticsLabel('White is better'), findsOneWidget);
      expect(find.byType(ScoreTile), findsNothing);

      await tester.choose(playEvaluationNumberProvider, isOn: true);
      await tester.pumpAndSettle();
      expect(find.text('+1.5'), findsOneWidget);
      expect(find.bySemanticsLabel('White is better'), findsOneWidget);
      // It is about the position that the user looks at.
      await tester.tapAndSettle(find.byTooltip('Back'));
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(find.text('+0.3'), findsOneWidget);
      await tester.choose(playEvaluationBarProvider, isOn: false);
      await tester.pumpAndSettle();
      expect(find.byType(EvaluationBar), findsNothing);
      expect(find.byType(ScoreTile), findsNothing);
      semantics.dispose();
    });

    testWidgets('is still there when the game is over', (tester) async {
      await tester.startGame(
        from: '6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1',
        on: [playEvaluationBarProvider, playEvaluationNumberProvider],
      );
      await tester.say('mate 1', 'd1d8');
      expect(find.text('#1'), findsOneWidget);
      await tester.tapMoves(['d1d8']);
      await tester.letOpponentMove();
      expect(find.text('You won!'), findsOneWidget);
      expect(find.text('#'), findsOneWidget);
    });
  });

  group('without help', () {
    Future<void> expectNoHelp(WidgetTester tester) async {
      expect(find.byTooltip('Hint'), findsNothing);
      expect(find.byTooltip('Take back'), findsNothing);
      expect(find.byType(EvaluationBar), findsNothing);
      expect(find.byType(ScoreTile), findsNothing);
      final line = tester.line;
      tester.play.takeBack();
      await tester.play.giveHint();
      await tester.pumpAndSettle();
      expect((tester.line, tester.game.hintStep), (line, null));
      await tester.tapAndSettle(find.byTooltip('More'));
      expect(find.text('Comment on my moves'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.byTooltip('Without help'));
      expect(find.textContaining('You chose to play this game without help.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Close'));
    }

    testWidgets('there is none, whatever is on, also after a restart', (tester) async {
      await tester.startApp(screen: Screens.tablet);
      for (final setting in [
        pauseAtMistakesProvider,
        explainMovesProvider,
        judgeOpponentProvider,
        playEvaluationBarProvider,
        playEvaluationNumberProvider,
      ]) {
        await tester.choose(setting, isOn: true);
      }
      await tester.openScreen('Play');
      Switch comments() => tester.widget(
        find.descendant(
          of: find.widgetWithText(SwitchListTile, 'Comment on my moves'),
          matching: find.byType(Switch),
        ),
      );
      expect(comments().value, isTrue);
      await tester.tapAndSettle(find.text('Without help'));
      expect((comments().value, comments().onChanged), (false, null));
      await tester.tapAndSettle(find.text('White'));
      await tester.tapAndSettle(startGameButton);
      maia.moves.addAll(['e7e5', 'd8h4']);
      await tester.tapMoves(['f2f3']);
      await tester.letOpponentMove();
      expect(tester.line, 'f3 e5');
      expect(find.text('Your move'), findsOneWidget);
      expect(tester.game.coach.found, isEmpty);
      await expectNoHelp(tester);

      await tester.startApp(screen: Screens.tablet);
      // The choice for the next game changes nothing about this one.
      expect(tester.container().read(withoutHelpProvider), isTrue);
      await tester.choose(withoutHelpProvider, isOn: false);
      await tester.openScreen('Play');
      expect(tester.line, 'f3 e5');
      await expectNoHelp(tester);

      maia.moves.add('d8h4');
      await tester.tapMoves(['g2g4']);
      await tester.letOpponentMove();
      expect(find.text('You lost'), findsOneWidget);
      expect(find.byTooltip('Open on the board'), findsOneWidget);

      await tester.tapAndSettle(find.text('Rematch'));
      await tester.letOpponentMove();
      expect((tester.game.setup.side, tester.game.setup.hasHelp), (Side.black, false));
      await expectNoHelp(tester);
    });

    test('is saved with the game, and what 1.8.0 has saved is a game with help', () {
      PlayState start({required bool hasHelp}) => PlayState(
        setup: GameSetup(opponent: _maia, side: Side.white, timeControl: null, hasHelp: hasHelp),
        game: Game(),
        times: const [],
      );
      expect(readPlay(writePlay(start(hasHelp: false)))!.setup.hasHelp, isFalse);
      expect(readPlay(writePlay(start(hasHelp: true)))!.setup.hasHelp, isTrue);
      // An older version understands what this one writes.
      expect(writePlay(start(hasHelp: true)), isNot(contains('elp')));

      final old = readPlay(
        '{"version":1,"opponent":{"character":"comet","rating":1200},"side":"black",'
        '"time":[3,2],"moves":["e2e4"],"tags":{"Event":"RookLab","White":"Comet 1200",'
        '"Black":"You"},"left":[[180000,180000],[181500,180000]]}',
      )!;
      expect(old.setup.hasHelp, isTrue);
      expect((old.setup.side, old.line.line, old.canTakeBack), (Side.black, 'e4', false));
    });
  });

  group('what is known', () {
    final line = Game().playAll(['e2e4', 'e7e5', 'g1f3']);
    AnalysedPosition position(Score score, [String moves = '']) => AnalysedPosition(score, [
      for (final uci in moves.split(' '))
        if (uci.isNotEmpty) move(uci),
    ]);

    test('goes on to the next position after the best move', () {
      const mate = MateScore(Side.white, 3);
      for (final (before, after) in [
        (const PawnScore(30), const PawnScore(30)),
        (mate, const MateScore(Side.white, 2)),
        // Black mates just as fast as before.
        (const MateScore(Side.black, 3), const MateScore(Side.black, 3)),
      ]) {
        final coach = Coach(found: {2: position(before, 'g1f3 b8c6')}).afterBestMove(line)!;
        expect(coach.found[3]!.score, after);
        expect(coach.found[3]!.line, [move('b8c6')]);
      }
      expect(Coach(found: {2: position(mate, 'f1c4')}).afterBestMove(line), isNull);
      expect(const Coach().afterBestMove(line), isNull);
    });

    test('is cut off where the game is', () {
      final coach = Coach(
        found: {for (var i = 0; i < 4; i++) i: position(PawnScore(i))},
        pause: PauseStep.answer,
      ).before(line.back());
      expect(coach.found.keys, [0, 1, 2]);
      expect(coach.pause, isNull);
    });

    test('is not said about a position that nobody has looked at for long', () {
      expect(Coach(found: {1: position(const PawnScore(5))}).scoreOf(line), const PawnScore(5));
      expect(Coach(found: {0: position(const PawnScore(5))}).scoreOf(line), isNull);
      final stalemate = gameFrom('k7/2Q5/8/8/8/8/8/K7 b - - 0 1');
      expect(const Coach().scoreOf(stalemate), const PawnScore(0));
    });
  });

  test('there is only help against the computer', () {
    const help = Help(comments: true, pausesAtBlunders: true);
    for (final player in const [Person(), _maia]) {
      final setup = GameSetup.between(white: player, black: player, timeControl: null);
      expect(help.within(setup), Help.none);
    }
  });
}

extension on WidgetTester {
  /// The engine looks at both positions again.
  Future<void> blunderIsFoundAgain() async {
    await say('cp 20', 'g1f3 d7d6');
    await say('cp 900', 'e8f7 d2d4');
    await letOpponentMove();
  }
}
