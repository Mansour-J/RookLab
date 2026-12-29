import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/features/board/board_screen.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_options.dart';
import 'package:rooklab/features/play/play_setup.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/features/settings/settings_screen.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/notation/move_field.dart';
import 'package:rooklab/notation/move_list.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/games.dart';

const _maia = MaiaOpponent(1500);

extension on WidgetTester {
  PlayController get play => container().read(playProvider.notifier);
  PlayState get game => container().read(playProvider)!;

  /// Starts a game without going through the choices. `coach_test.dart` is about those that pause.
  Future<void> startGame({
    Opponent opponent = _maia,
    Side side = Side.white,
    TimeControl? timeControl,
    bool hasFeedback = false,
    Size screen = Screens.phone,
  }) async {
    await startApp(screen: screen);
    await container().read(playFeedbackProvider.notifier).select(hasFeedback);
    await container().read(pauseAtBlundersProvider.notifier).select(false);
    await openScreen('Play');
    play.start(
      GameSetup(opponent: opponent, side: side, timeControl: timeControl),
      userName: 'You',
    );
    await pumpAndSettle();
  }

  /// Stops the clock, because a test may not leave a timer behind.
  Future<void> endGame() async {
    play.close();
    await pumpAndSettle();
  }

  /// Gives the opponent the time that it always takes.
  Future<void> letOpponentMove() async {
    await pump(const Duration(milliseconds: 700));
    await pumpAndSettle();
  }

  Future<void> playAndWait(List<String> moves) async {
    for (final uci in moves) {
      await tapMoves([uci]);
      await letOpponentMove();
    }
  }
}

void main() {
  group('the players', () {
    const stockfish = StockfishOpponent(3);

    test('are the user and the computer', () {
      for (final side in Side.values) {
        final setup = GameSetup(opponent: _maia, side: side, timeControl: null);
        expect(setup.playerOf(side), isA<Person>());
        expect(setup.playerOf(side.opposite), _maia);
        expect((setup.side, setup.below, setup.opponent), (side, side, _maia));
        expect(setup.downloads, {Download.maia});
        final PlayState(:mover, :isUsersTurn) = PlayState(setup: setup, game: Game(), times: []);
        expect((mover is Person, isUsersTurn), (side == Side.white, side == Side.white));

        final GameSetup(side: next, :opponent) = setup.rematch;
        expect((next, opponent), (side.opposite, _maia));
      }
    });

    test('are nobody in particular if both are people, or both are not', () {
      for (final (white, black, downloads) in const [
        (Person(), Person(), <Download>{}),
        (_maia, stockfish, {Download.maia, Download.stockfish}),
      ]) {
        final setup = GameSetup.between(white: white, black: black, timeControl: null);
        expect((setup.playerOf(Side.white), setup.playerOf(Side.black)), (white, black));
        expect((setup.side, setup.below, setup.opponent), (null, Side.white, null));
        expect(setup.downloads, downloads);
      }
    });
  });

  group('the choices', () {
    testWidgets('lead to a page with more of them, and so do the settings', (tester) async {
      await tester.startApp();
      bool isOn() => tester.container().read(playFeedbackProvider);
      for (final (name, screen) in [('Play', PlaySetup), ('Settings', SettingsScreen)]) {
        await tester.openScreen(name);
        final link = find.text('While you play');
        await tester.scrollUntilVisible(
          link,
          100,
          scrollable: find
              .descendant(of: find.byType(screen), matching: find.byType(Scrollable))
              .first,
        );
        await tester.pumpAndSettle();
        await tester.tapAndSettle(link);
        final wasOn = isOn();
        await tester.tapAndSettle(
          find.descendant(of: find.byType(PlayOptions), matching: find.byType(Switch)).first,
        );
        expect(isOn(), !wasOn);
        await tester.tapAndSettle(find.byType(BackButton));
        expect(find.byType(PlayOptions), findsNothing);
        expect(find.byType(screen), findsOneWidget);
      }
    });

    testWidgets('start the game that was chosen, and are kept', (tester) async {
      await tester.startApp(screen: Screens.tablet);
      await tester.openScreen('Play');
      expect(find.text('Rating 1100'), findsOneWidget);
      await tester.drag(find.byType(Slider), const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Rating 2600'), findsOneWidget);
      await tester.tapAndSettle(find.text('Black'));
      await tester.tapAndSettle(find.text('3+2'));
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
      expect(find.text('Maia 2600'), findsOneWidget);
      expect(tester.orientation, Side.black);
      expect(find.text('3:00'), findsNWidgets(2));
      await tester.letOpponentMove();
      expect(maia.ratings, [2600]);
      expect(tester.game.line.moves, hasLength(1));

      tester.play.close();
      await tester.startApp(screen: Screens.tablet);
      await tester.openScreen('Play');
      expect(find.text('Rating 2600'), findsOneWidget);
    });

    testWidgets('can go back and forth between the opponents', (tester) async {
      final semantics = tester.ensureSemantics();
      await tester.startApp();
      await tester.openScreen('Play');
      for (final toEnd in const [Offset(-600, 0), Offset(600, 0)]) {
        await tester.drag(find.byType(Slider), toEnd);
        await tester.pumpAndSettle();
        for (var i = 0; i < 2; i++) {
          await tester.tapAndSettle(find.text('Stockfish'));
          expect(tester.takeException(), isNull);
          expect(find.textContaining('Level 1'), findsOneWidget);
          await tester.tapAndSettle(find.text('Maia'));
          expect(tester.takeException(), isNull);
          expect(find.textContaining('Rating'), findsOneWidget);
        }
      }
      semantics.dispose();
    });

    testWidgets('lead to a character with a rating', (tester) async {
      await tester.startApp();
      await tester.openScreen('Play');
      await tester.tapAndSettle(find.text('Bots'));
      expect(find.textContaining('Brings out its queen'), findsOneWidget);
      await tester.tapAndSettle(find.text('Granite'));
      expect(find.textContaining('Brings out its queen'), findsNothing);
      expect(find.textContaining('defends everything'), findsOneWidget);
      expect(find.text('Rating 1100'), findsOneWidget);
      await tester.ensureVisible(find.text('Black'));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Black'));
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
      expect(find.text('Granite 1100'), findsOneWidget);
      await tester.letOpponentMove();
      expect(maia.ratings, [1100]);
      expect(maia.choosers, [Character.granite.choose]);

      tester.play.close();
      await tester.startApp();
      await tester.openScreen('Play');
      expect(find.textContaining('defends everything'), findsOneWidget);
    });

    testWidgets('lead to a program of the past, with as many levels as it has', (tester) async {
      await tester.startApp(screen: Screens.tablet);
      await tester.container().read(playFeedbackProvider.notifier).select(false);
      await tester.container().read(pauseAtBlundersProvider.notifier).select(false);
      await tester.openScreen('Play');
      await tester.tapAndSettle(find.text('Bots'));
      await tester.tapAndSettle(find.text('Sargon'));
      await tester.drag(find.byType(Slider), const Offset(600, 0));
      await tester.pumpAndSettle();
      expect(find.text('Level 4 of 4'), findsOneWidget);
      expect(
        find.text(
          'Looks 4 moves ahead, about as strong as Maia at ${Classic.sargon.strengths.last}',
        ),
        findsOneWidget,
      );
      await tester.tapAndSettle(find.text('Turochamp'));
      expect(find.text('Level 2 of 2'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tapAndSettle(find.text('White'));
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
      expect(find.text('Turochamp level 2'), findsOneWidget);
      await tester.playAndWait(['e2e4', 'd2d4']);
      expect(tester.game.line.moves, hasLength(4));
      expect(classics.asked, [(Classic.turochamp, 2, 1), (Classic.turochamp, 2, 3)]);
      expect(maia.ratings, isEmpty);
    });

    testWidgets('lead to Stockfish at a level', (tester) async {
      await tester.startApp(screen: Screens.tablet);
      await tester.openScreen('Play');
      await tester.tapAndSettle(find.text('Stockfish'));
      expect(find.text('Level 1 of 8'), findsOneWidget);
      expect(find.textContaining('learn more from Maia'), findsOneWidget);
      await tester.tapAndSettle(find.text('White'));
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
      expect(find.text('Stockfish level 1'), findsOneWidget);
    });
  });

  group('a game with Maia', () {
    testWidgets('goes back and forth', (tester) async {
      await tester.startGame();
      maia.moves.addAll(['e7e5', 'b8c6']);
      expect(find.text('Your move'), findsOneWidget);
      await tester.tapMoves(['e2e4']);
      expect(find.text('Maia 1500 is thinking'), findsOneWidget);
      // It is not the turn of the user.
      await tester.tapMoves(['d2d4']);
      expect(tester.game.line.line, 'e4');
      await tester.letOpponentMove();
      await tester.playAndWait(['g1f3']);
      expect(tester.game.line.line, 'e4 e5 Nf3 Nc6');
      expect(maia.ratings, [1500, 1500]);
    });

    testWidgets('ends with mate, goes to the library, and can be analysed', (tester) async {
      await tester.startGame();
      maia.moves.addAll(['f7f6', 'g7g5']);
      await tester.playAndWait(['e2e4', 'd2d4', 'd1h5']);
      expect(find.text('You won!'), findsOneWidget);
      expect(find.text('Checkmate'), findsOneWidget);
      final row = tester.library.state.single;
      expect((row.white, row.black, row.result), ('You', 'Maia 1500', '1-0'));
      expect(row.userSide, Side.white);
      await tester.tap(find.text('Analyse'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(ReportScreen), findsOneWidget);
      expect(tester.library.state, hasLength(1));
      engine.die();
      await tester.pumpAndSettle();
    });

    testWidgets('a rematch is with the other side', (tester) async {
      await tester.startGame();
      tester.play.resign();
      await tester.pumpAndSettle();
      // Nothing was played, so there is nothing to keep.
      expect(tester.library.state, isEmpty);
      await tester.tapAndSettle(find.text('Rematch'));
      expect(tester.orientation, Side.black);
      await tester.letOpponentMove();
      expect(tester.game.isUsersTurn, isTrue);
      tester.play.resign();
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.byTooltip('New game'));
      expect(find.byType(PlaySetup), findsOneWidget);
    });

    testWidgets('moves can be taken back, also while it thinks', (tester) async {
      await tester.startGame();
      // The second is thought of, but no longer needed.
      maia.moves.addAll(['e7e5', 'b8c6', 'd7d5']);
      await tester.playAndWait(['e2e4']);
      await tester.tapMoves(['g1f3']);
      await tester.tapAndSettle(find.byTooltip('Take back'));
      await tester.letOpponentMove();
      expect(tester.game.line.line, 'e4 e5');
      await tester.tapAndSettle(find.byTooltip('Take back'));
      expect(tester.game.line.line, '');
      await tester.playAndWait(['d2d4']);
      expect(tester.game.line.line, 'd4 d5');
    });

    testWidgets('on a phone the moves are on a tab of their own', (tester) async {
      for (final screen in [Screens.phone, Screens.smallPhone]) {
        await tester.startGame(screen: screen);
        maia.moves.addAll(['e7e5']);
        await tester.playAndWait(['e2e4']);
        expect(find.byTooltip('Hint').hitTestable(), findsOneWidget);
        expect(find.byType(MoveList).hitTestable(), findsNothing);

        await tester.fling(find.text('Your move'), const Offset(-250, 0), 1000);
        await tester.pumpAndSettle();
        expect(find.byTooltip('Hint').hitTestable(), findsNothing);
        await tester.tapAndSettle(find.text('e4').hitTestable());
        expect(tester.game.game.isAtEnd, isFalse);
        await tester.tapAndSettle(find.text('Back to the game').hitTestable());
        expect(tester.game.game.isAtEnd, isTrue);

        await tester.tapAndSettle(find.widgetWithText(Tab, 'Game'));
        expect(find.byTooltip('Hint').hitTestable(), findsOneWidget);
        await tester.endGame();
      }
    });

    testWidgets('larger screens have room for all of it', (tester) async {
      for (final screen in [Screens.tablet, Screens.tabletSideways, Screens.desktop]) {
        await tester.startGame(screen: screen);
        expect(find.byType(Tab), findsNothing);
        expect(find.byTooltip('Hint').hitTestable(), findsOneWidget);
        await tester.endGame();
      }
    });

    testWidgets('looking back does not disturb the game', (tester) async {
      await tester.startGame(screen: Screens.desktop);
      maia.moves.addAll(['e7e5']);
      await tester.playAndWait(['e2e4']);
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      await tester.pressKey(LogicalKeyboardKey.arrowLeft);
      expect(find.text('Move to play on from here'), findsOneWidget);
      // That begins with a question.
      await tester.tapMoves(['d2d4']);
      await tester.tapAndSettle(find.text('Cancel'));
      expect(tester.game.line.line, 'e4 e5');
      await tester.tapAndSettle(find.text('Back to the game'));
      expect(tester.game.game.isAtEnd, isTrue);
      for (final (key, line) in [
        (LogicalKeyboardKey.home, ''),
        (LogicalKeyboardKey.arrowRight, 'e4'),
        (LogicalKeyboardKey.end, 'e4 e5'),
      ]) {
        await tester.pressKey(key);
        expect(tester.game.game.line, line, reason: '$key');
      }
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(tester.game.game.line, 'e4');
      await tester.tapAndSettle(find.byTooltip('Forward'));
      expect(tester.game.game.line, 'e4 e5');
    });

    testWidgets('resigning asks first', (tester) async {
      await tester.startGame();
      await tester.playAndWait(['e2e4']);
      await tester.chooseFromMenu('Resign');
      await tester.tapAndSettle(find.text('Keep playing'));
      expect(tester.game.end, isNull);
      await tester.chooseFromMenu('Resign');
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Resign'));
      expect(find.text('You lost'), findsOneWidget);
      expect(tester.library.state.single.result, '0-1');
      // Once it is over, it is not kept a second time.
      await tester.tapAndSettle(find.byTooltip('New game'));
      expect(tester.library.state.single.result, '0-1');
    });

    testWidgets('another can begin without resigning', (tester) async {
      await tester.startGame(side: Side.black);
      await tester.letOpponentMove();
      expect(tester.game.line.moves, hasLength(1));
      // Nothing would be lost.
      await tester.chooseFromMenu('New game');
      expect(find.byType(PlaySetup), findsOneWidget);
      expect(tester.library.state, isEmpty);

      await tester.startGame(side: Side.black);
      await tester.letOpponentMove();
      await tester.playAndWait(['e7e5']);
      final line = tester.game.line.line;
      await tester.chooseFromMenu('New game');
      expect(find.text('Do you want to start a new game?'), findsOneWidget);
      await tester.tapAndSettle(find.text('Keep playing'));
      expect(tester.game.line.line, line);
      expect(tester.library.state, isEmpty);
      await tester.chooseFromMenu('New game');
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'New game'));
      expect(find.byType(PlaySetup), findsOneWidget);
      final kept = tester.library.state.single;
      expect((kept.moves, kept.result, kept.side), (3, '*', 'black'));
    });

    testWidgets('one that is left for a position is kept as well', (tester) async {
      await tester.startGame();
      await tester.playAndWait(['e2e4']);
      tester
          .container()
          .read(playStartProvider.notifier)
          .select(positionFrom('6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1'), Side.white);
      await tester.pumpAndSettle();
      expect(find.textContaining('It stays under “Other games”'), findsOneWidget);
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
      final kept = tester.library.state.single;
      expect((kept.moves, kept.result, kept.side), (2, '*', 'white'));
    });

    testWidgets('a draw can be claimed when the rules allow it', (tester) async {
      await tester.startGame();
      maia.moves.addAll(['g8f6', 'f6g8', 'g8f6', 'f6g8']);
      await tester.playAndWait(['g1f3', 'f3g1', 'g1f3', 'f3g1']);
      expect(find.text('You can claim a draw'), findsOneWidget);
      await tester.chooseFromMenu('Claim a draw');
      expect(find.text('Draw'), findsOneWidget);
      expect(find.text('Threefold repetition'), findsOneWidget);
      expect(tester.library.state.single.result, '1/2-1/2');
    });

    testWidgets('it can be started again when it breaks down', (tester) async {
      await tester.startGame();
      maia.isBroken = true;
      await tester.playAndWait(['e2e4']);
      expect(find.text('The engine has stopped working.'), findsOneWidget);
      maia.isBroken = false;
      await tester.tapAndSettle(find.text('Try again'));
      await tester.letOpponentMove();
      expect(tester.game.isUsersTurn, isTrue);
    });

    testWidgets('moves can be typed', (tester) async {
      await tester.startGame(screen: Screens.desktop);
      await tester.typeMove('e4');
      await tester.typeMove('d4');
      expect(find.text('It is not your turn.'), findsOneWidget);
      await tester.letOpponentMove();
      expect(tester.game.line.moves, hasLength(2));
    }, variant: windows);

    testWidgets('a phone has a field for moves when it is asked for', (tester) async {
      await tester.startGame();
      expect(find.byType(MoveField), findsNothing);
      await tester.chooseFromMenu('Type a move');
      await tester.typeMove('e4');
      await tester.letOpponentMove();
      expect(tester.game.line.moves, hasLength(2));
      await tester.tapAndSettle(find.byTooltip('Close'));
      expect(find.byType(MoveField), findsNothing);
    });

    testWidgets('is still over when the app starts again', (tester) async {
      await tester.startGame();
      await tester.playAndWait(['e2e4']);
      tester.play.resign();
      await tester.pumpAndSettle();
      await tester.startApp();
      await tester.openScreen('Play');
      expect(find.text('You lost'), findsOneWidget);
      expect(find.text('You resigned'), findsOneWidget);
      // It is in the library already.
      expect(tester.library.state, hasLength(1));
    });

    testWidgets('is still there when the app starts again', (tester) async {
      await tester.startGame(timeControl: const TimeControl(5, 0));
      maia.moves.addAll(['e7e5']);
      await tester.playAndWait(['e2e4']);
      await tester.startApp();
      await tester.openScreen('Play');
      expect(tester.game.line.line, 'e4 e5');
      expect(find.text('Maia 1500'), findsOneWidget);
      expect(find.text('5:00'), findsNWidgets(2));
      await tester.playAndWait(['g1f3']);
      expect(tester.game.line.moves, hasLength(4));
      await tester.endGame();
    });

    testWidgets('a damaged file is no reason not to start', (tester) async {
      savedTexts['play.json'] = '{"version": 1, "moves": ["e2e5"], "opponent": {"maia": 1500}}';
      await tester.startApp();
      await tester.openScreen('Play');
      expect(tester.takeException(), isNotNull);
      expect(find.byType(PlaySetup), findsOneWidget);
    });

    test('every opponent is stored, and found again', () {
      for (final opponent in [
        _maia,
        const StockfishOpponent(8),
        for (final character in Character.values) CharacterOpponent(character, 1400),
        for (final classic in Classic.values) ClassicOpponent(classic, classic.levels),
      ]) {
        final state = PlayState(
          setup: GameSetup(opponent: opponent, side: Side.white, timeControl: null),
          game: Game(),
          times: const [],
        );
        final found = readPlay(writePlay(state))!.setup.opponent!;
        expect((found.runtimeType, found.name), (opponent.runtimeType, opponent.name));
      }
    });

    test('a text that is no game is not read', () {
      const start = '{"version": 1, "opponent": {"maia": 1500}';
      for (final text in [
        '{"version": 3}',
        '$start, "moves": ["nonsense"]}',
        // A clock without times.
        '$start, "moves": ["e2e4"], "time": [3, 2], "left": [[180000, 180000]]}',
      ]) {
        expect(() => readPlay(text), throwsFormatException, reason: text);
      }
      expect(readPlay(writePlay(null)), isNull);
    });

    test('an opponent that does not exist is not one', () {
      for (final opponent in const [
        '{"character": "nobody", "rating": 1500}',
        '{"classic": "deepBlue", "level": 1}',
        '{"classic": "turochamp", "level": 3}',
        '{"stockfish": 9}',
        'null',
      ]) {
        expect(
          () => readPlay('{"version": 1, "moves": [], "opponent": $opponent}'),
          throwsFormatException,
          reason: opponent,
        );
      }
    });
  });

  group('the clock', () {
    testWidgets('runs for the side to move, and adds the increment', (tester) async {
      await tester.startGame(timeControl: const TimeControl(3, 2));
      await tester.pump(const Duration(seconds: 30));
      // Not before the first move.
      expect(find.text('3:00'), findsNWidgets(2));
      await tester.playAndWait(['e2e4']);
      expect(tester.play.timeLeft(Side.white), greaterThan(const Duration(minutes: 3)));
      await tester.pump(const Duration(seconds: 62));
      expect(find.text('2:00'), findsOneWidget);
      await tester.tapMoves(['d2d4']);
      expect(find.text('2:02'), findsOneWidget);
      await tester.letOpponentMove();
      await tester.tapAndSettle(find.byTooltip('Take back'));
      expect(tester.play.timeLeft(Side.white), greaterThan(const Duration(minutes: 3)));
      await tester.endGame();
    });

    testWidgets('stands still while the user is elsewhere', (tester) async {
      await tester.startGame(timeControl: const TimeControl(3, 0));
      await tester.playAndWait(['e2e4']);
      await tester.openScreen('Settings');
      final left = tester.play.timeLeft(Side.white);
      await tester.pump(const Duration(minutes: 5));
      expect(tester.play.timeLeft(Side.white), left);
      await tester.openScreen('Play');
      await tester.pump(const Duration(seconds: 10));
      expect(tester.play.timeLeft(Side.white), lessThan(left - const Duration(seconds: 9)));
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      final hidden = tester.play.timeLeft(Side.white);
      await tester.pump(const Duration(minutes: 5));
      expect(tester.play.timeLeft(Side.white), hidden);
      tester.binding
        ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
        ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.endGame();
    });

    testWidgets('ends the game', (tester) async {
      await tester.startGame(timeControl: const TimeControl(1, 0));
      await tester.playAndWait(['e2e4']);
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(find.text('You lost'), findsOneWidget);
      expect(find.text('Your time is up'), findsOneWidget);
      expect(tester.library.state.single.result, '0-1');
    });
  });

  group('Stockfish', () {
    testWidgets('plays with the strength of its level, and with its own choice', (tester) async {
      await tester.startGame(opponent: const StockfishOpponent(3));
      await tester.tapMoves(['e2e4']);
      expect(engine.commands, contains('setoption name Skill Level value 3'));
      expect(engine.go, 'go depth 3 movetime 200');
      engine
        ..report(3, ['cp 30 pv e7e5'])
        ..finish('c7c5 ponder g1f3');
      await tester.letOpponentMove();
      expect(tester.game.line.line, 'e4 c5');
    });

    testWidgets('does its best on the highest level, but watches the clock', (tester) async {
      await tester.startGame(
        opponent: const StockfishOpponent(8),
        timeControl: const TimeControl(1, 0),
        side: Side.black,
      );
      expect(engine.go, 'go movetime 2000');
      expect(engine.commands.join(), isNot(contains('Skill')));
      engine.finish();
      await tester.letOpponentMove();
      expect(tester.game.line.line, 'e4');
      await tester.endGame();
    });

    testWidgets('can be started again when it has gone', (tester) async {
      await tester.startGame(opponent: const StockfishOpponent(1));
      await tester.tapMoves(['e2e4']);
      engine.die();
      await tester.letOpponentMove();
      expect(find.text('The engine has stopped working.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Try again'));
      engine.finish('e7e5');
      await tester.letOpponentMove();
      expect(tester.game.line.line, 'e4 e5');
    });
  });

  testWidgets('from a position, the user can take the other side', (tester) async {
    await tester.startGame();
    await tester.playAndWait(['e2e4']);
    tester
        .container()
        .read(playStartProvider.notifier)
        .select(positionFrom('6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1'), Side.white);
    await tester.pumpAndSettle();
    expect(find.textContaining('This ends the game that you are playing now'), findsOneWidget);
    expect(find.text('You make the first move.'), findsOneWidget);
    await tester.ensureVisible(find.text('Black'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Black'));
    await tester.scrollUntilVisible(
      find.text('The computer makes the first move.'),
      -200,
      scrollable: find.byType(Scrollable).first,
    );
    maia.moves.add('d1d8');
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
    await tester.letOpponentMove();
    expect(tester.game.setup.side, Side.black);
    expect(find.text('You lost'), findsOneWidget);
  });

  group('help', () {
    testWidgets('comments can be switched, before a game and during it', (tester) async {
      await tester.startApp(screen: Screens.tablet);
      await tester.openScreen('Play');
      bool isOn() => tester.container().read(playFeedbackProvider);
      final before = isOn();
      await tester.tapAndSettle(find.text('Comment on my moves'));
      expect(isOn(), !before);
      await tester.tapAndSettle(find.text('White'));
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
      await tester.chooseFromMenu('Comment on my moves');
      expect(isOn(), before);
    });

    testWidgets('a hint says when the engine has gone', (tester) async {
      await tester.startGame();
      await tester.tapAndSettle(find.byTooltip('Hint'));
      engine.die();
      await tester.pumpAndSettle();
      expect(find.text('The engine has stopped working.'), findsOneWidget);
      await tester.tapAndSettle(find.text('Try again'));
      expect(find.text('Your move'), findsOneWidget);
    });

    testWidgets('a hint names the piece first, and then the move', (tester) async {
      await tester.startGame();
      await tester.tapAndSettle(find.byTooltip('Hint'));
      engine
        ..report(14, ['cp 30 pv g1f3 d7d5'])
        ..finish('g1f3');
      await tester.pumpAndSettle();
      expect(find.text('Look at your knight on g1'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Hint'));
      expect(find.text('♞f3 is a good move here'), findsOneWidget);
      await tester.playAndWait(['g1f3']);
      expect(find.text('Your move'), findsOneWidget);
    });

    testWidgets('a hint that nobody waits for is forgotten', (tester) async {
      await tester.startGame();
      await tester.tapAndSettle(find.byTooltip('Hint'));
      await tester.openScreen('Settings');
      await tester.openScreen('Play');
      expect(find.text('Your move'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Hint'));
      engine
        ..report(14, ['cp 30 pv e2e4 e7e5'])
        ..finish();
      await tester.pumpAndSettle();
      expect(find.text('Look at your pawn on e2'), findsOneWidget);
    });

    testWidgets('comments on a bad move, with a better one', (tester) async {
      await tester.startGame(hasFeedback: true);
      engine
        ..report(14, ['cp 30 pv e2e4 e7e5'])
        ..finish();
      await tester.pumpAndSettle();
      maia.moves.addAll(['e7e5', 'd8h4']);
      await tester.tapMoves(['f2f3']);
      expect(engine.position, endsWith('moves f2f3'));
      engine
        ..report(14, ['cp 250 pv e7e5'])
        ..finish('e7e5');
      await tester.letOpponentMove();
      expect(find.text('1. f3 is a blunder'), findsOneWidget);
      expect(find.text('Best: e4 · Your move'), findsOneWidget);
    });

    testWidgets('praises the best move without asking again', (tester) async {
      await tester.startGame(hasFeedback: true);
      engine
        ..report(14, ['cp 30 pv e2e4 e7e5'])
        ..finish();
      await tester.pumpAndSettle();
      final asked = engine.commands.where((command) => command.startsWith('go')).length;
      await tester.tapMoves(['e2e4']);
      expect(engine.commands.where((command) => command.startsWith('go')), hasLength(asked));
      await tester.letOpponentMove();
      expect(find.text('1. e4 is the best move'), findsOneWidget);
    });

    testWidgets('a game with Maia goes on without the engine', (tester) async {
      await tester.startGame(hasFeedback: true);
      engine.die();
      await tester.pumpAndSettle();
      await tester.playAndWait(['e2e4']);
      expect(tester.game.line.moves, hasLength(2));
    });
  });

  testWidgets('a game can be opened on the board', (tester) async {
    await tester.startGame();
    await tester.playAndWait(['e2e4']);
    tester.play.resign();
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.byTooltip('Open on the board'));
    expect(find.byType(BoardScreen), findsOneWidget);
    expect(tester.piecesOnBoard, contains('4P3'));
  });
}
