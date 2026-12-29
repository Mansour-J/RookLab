import 'package:dartchess/dartchess.dart' show Chess, Position, Setup, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/play/bot_manners.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/game_switches.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/notation/evaluation_bar.dart';

import '../support/app.dart';
import '../support/downloads.dart';
import '../support/games.dart';
import '../support/play.dart';

/// Kings and pawns, with enough to do for both sides.
Position _atMove(int number, {Side turn = Side.white}) =>
    Chess.fromSetup(Setup.parseFen('4k3/pppp4/8/8/8/8/PPPP4/4K3 ${turn.name[0]} - - 0 $number'));

/// None of these takes anything.
const _moves = ['a2a3', 'b2b3', 'c2c3', 'd2d3', 'a3a4', 'b3b4', 'c3c4', 'd3d4', 'e1e2', 'e2e3'];
const _answers = ['a7a6', 'b7b6', 'c7c6', 'd7d6', 'a6a5', 'b6b5', 'c6c5', 'd6d5', 'e8e7', 'e7e6'];

void main() {
  final offer = find.text('Maia 1500 offers a draw');

  group('a long and level game', () {
    /// Plays [turns] in which Stockfish sees nothing for anybody.
    Future<void> playLevel(WidgetTester tester, int turns, {int from = 0}) async {
      for (final move in _moves.skip(from).take(turns)) {
        await tester.judge('cp 12');
        await tester.playAndWait([move]);
      }
    }

    testWidgets('makes the opponent offer a draw, which the user can take', (tester) async {
      await tester.startPlaying(from: _atMove(41), answers: _answers);
      await playLevel(tester, 7);
      expect(offer, findsNothing);
      await tester.judge('cp -20');
      expect(offer, findsOneWidget);
      expect(find.text('Your next move declines it'), findsOneWidget);
      await tester.tapAndSettle(find.text('Accept'));
      expect(find.text('Draw'), findsOneWidget);
      expect(find.text('By agreement'), findsOneWidget);
      expect(tester.game.end, (reason: EndReason.agreement, winner: null));
      expect(tester.library.state.single.result, '1/2-1/2');

      // It is still there after a restart.
      await tester.startApp();
      await tester.openScreen('Play');
      expect(find.text('By agreement'), findsOneWidget);
    });

    testWidgets('a move declines it, and nobody asks again for a good while', (tester) async {
      await tester.startPlaying(from: _atMove(41), answers: _answers);
      await playLevel(tester, 7);
      await tester.judge('cp 0');
      expect(offer, findsOneWidget);
      // Nothing has to be answered first.
      await tester.playAndWait([_moves[7]]);
      expect(offer, findsNothing);
      expect(find.text('Your move'), findsOneWidget);
      // So there is nothing to judge.
      expect(engine.isClosed, isTrue);
    });

    testWidgets('is the same without help, and nobody says more about it', (tester) async {
      await tester.startPlaying(
        from: _atMove(41),
        answers: _answers,
        hasFeedback: true,
        hasHelp: false,
        switches: {playEvaluationBarProvider: true},
      );
      await playLevel(tester, 7);
      expect(tester.game.review, isNull);
      expect(find.byType(EvaluationBar), findsNothing);
      await tester.judge('cp -20');
      expect(offer, findsOneWidget);
    });

    testWidgets('has to be long, too', (tester) async {
      await tester.startPlaying(from: _atMove(34), answers: _answers);
      await playLevel(tester, 7);
      await tester.judge('cp 0');
      expect(offer, findsOneWidget);
    });

    testWidgets('can also be one that the user plays as Black', (tester) async {
      await tester.startPlaying(side: Side.black, from: _atMove(41), answers: _moves.toList());
      await tester.letOpponentMove();
      for (final move in _answers.take(7)) {
        await tester.judge('cp 12');
        await tester.playAndWait([move]);
      }
      await tester.judge('cp 12');
      expect(offer, findsOneWidget);
    });

    testWidgets('starts again when somebody had a chance', (tester) async {
      await tester.startPlaying(from: _atMove(41), answers: _answers);
      await playLevel(tester, 6);
      await tester.judge('cp 60');
      await tester.playAndWait([_moves[6]]);
      await tester.judge('cp 0');
      expect(offer, findsNothing);
    });

    testWidgets('does not interrupt what the user has planned', (tester) async {
      await tester.startPlaying(
        from: _atMove(41),
        answers: _answers,
        switches: {premovesProvider: true},
      );
      await playLevel(tester, 6);
      await tester.judge('cp 0');
      await tester.tapMoves([_moves[6], _moves[7]]);
      expect(tester.game.premove, isNotNull);
      while (!tester.game.isUsersTurn) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      engine
        ..report(14, ['cp 0 pv a2a3'])
        ..finish();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.game.draw, isNull);
      await tester.letOpponentMove();
      await tester.letOpponentMove();
      expect(tester.game.line.moves, hasLength(16));
      await tester.judge('cp 0');
      expect(offer, findsOneWidget);
    });

    testWidgets('gives way to a hint', (tester) async {
      await tester.startPlaying(from: _atMove(41), answers: _answers);
      await playLevel(tester, 7);
      await tester.tap(find.byTooltip('Hint'));
      await tester.pump();
      engine
        ..report(14, ['cp 0 pv d3d4'])
        ..finish();
      await tester.pumpAndSettle();
      expect(offer, findsNothing);
      expect(find.text('Look at your pawn on d3'), findsOneWidget);
      await tester.playAndWait([_moves[7]]);
      await tester.judge('cp 0');
      expect(offer, findsOneWidget);
    });

    testWidgets('does not start the engine if nobody wants offers', (tester) async {
      await tester.startPlaying(
        from: _atMove(41),
        answers: _answers,
        switches: {botsOfferDrawsProvider: false},
      );
      await tester.playAndWait([_moves[0]]);
      expect(tester.container().read(engineProvider.exists), isFalse);
    });

    testWidgets('does not start the engine as long as it is a short one', (tester) async {
      await tester.startPlaying(answers: ['e7e5']);
      await tester.playAndWait(['e2e4']);
      expect(tester.container().read(engineProvider.exists), isFalse);
    });
  });

  group('the user offers a draw', () {
    Future<void> offerDraw(WidgetTester tester) async {
      await tester.chooseFromMenu('Offer a draw');
      await tester.tap(find.widgetWithText(FilledButton, 'Offer a draw'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('You offer a draw'), findsOneWidget);
    }

    Future<void> hear(WidgetTester tester, String score) async {
      engine
        ..report(14, ['$score pv a2a3'])
        ..finish();
      await tester.letOpponentMove();
    }

    testWidgets('and the opponent takes it when it stands worse', (tester) async {
      await tester.startPlaying(answers: ['e7e5']);
      await tester.playAndWait(['e2e4']);
      await offerDraw(tester);
      await hear(tester, 'cp 300');
      expect(find.text('Draw'), findsOneWidget);
      expect(find.text('By agreement'), findsOneWidget);
      expect(tester.library.state.single.result, '1/2-1/2');
    });

    testWidgets('and the opponent takes it late in a level game', (tester) async {
      await tester.startPlaying(from: _atMove(31), answers: _answers);
      await offerDraw(tester);
      await hear(tester, 'cp 10');
      expect(find.text('By agreement'), findsOneWidget);
    });

    testWidgets('and hears why not', (tester) async {
      await tester.startPlaying(answers: ['e7e5', 'b8c6']);
      await tester.playAndWait(['e2e4']);
      await offerDraw(tester);
      await hear(tester, 'cp 10');
      expect(find.text('Maia 1500 declines the draw'), findsOneWidget);
      expect(find.text('The game is still open'), findsOneWidget);

      // Asking again and again does not help.
      await tester.tapAndSettle(find.byTooltip('More'));
      expect(find.text('Again from move 12 on'), findsOneWidget);
      await tester.tapAndSettle(find.text('Offer a draw'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.game.draw, DrawTalk.tooEarly);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();

      await tester.playAndWait(['g1f3']);
      expect(find.text('Your move'), findsOneWidget);
      expect(tester.game.draw, isNull);
    });

    testWidgets('and hears that the opponent stands better', (tester) async {
      await tester.startPlaying(
        from: _atMove(50, turn: Side.black),
        side: Side.black,
      );
      await offerDraw(tester);
      await hear(tester, 'cp -300');
      expect(find.text('Maia 1500 declines the draw'), findsOneWidget);
      expect(find.text('It likes its position better'), findsOneWidget);
    });

    testWidgets('and hears no reason in a game without help', (tester) async {
      await tester.startPlaying(answers: ['e7e5'], hasHelp: false);
      await tester.playAndWait(['e2e4']);
      await offerDraw(tester);
      await hear(tester, 'cp -300');
      expect(tester.game.draw, DrawTalk.standsBetter);
      expect(find.text('Maia 1500 declines the draw'), findsOneWidget);
      // That would say how the game stands.
      expect(find.text('It likes its position better'), findsNothing);
    });

    testWidgets('and changes their mind with a move', (tester) async {
      await tester.startPlaying(answers: ['e7e5']);
      await offerDraw(tester);
      await tester.playAndWait(['e2e4']);
      await hear(tester, 'cp 900');
      expect(tester.game.end, isNull);
      expect(tester.moves, 'e4 e5');
      // That was no answer, so they can ask again.
      await tester.tapAndSettle(find.byTooltip('More'));
      expect(find.textContaining('Again from move'), findsNothing);
    });

    testWidgets('and goes away before there is an answer', (tester) async {
      await tester.startPlaying();
      await offerDraw(tester);
      await tester.openScreen('Training');
      await tester.pump(const Duration(seconds: 1));
      await tester.openScreen('Play');
      expect(find.text('Your move'), findsOneWidget);
      expect(tester.game.end, isNull);
    });

    testWidgets('and takes the one of the opponent with that', (tester) async {
      await tester.startPlaying(from: _atMove(41), answers: _answers);
      for (final move in _moves.take(7)) {
        await tester.judge('cp 0');
        await tester.playAndWait([move]);
      }
      await tester.judge('cp 0');
      expect(offer, findsOneWidget);
      await tester.chooseFromMenu('Offer a draw');
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Offer a draw'));
      expect(find.text('By agreement'), findsOneWidget);
    });

    testWidgets('but Stockfish stops working', (tester) async {
      await tester.startPlaying(answers: ['e7e5']);
      await offerDraw(tester);
      engine.die();
      await tester.letOpponentMove();
      expect(find.text('The engine has stopped working.'), findsOneWidget);
      await tester.playAndWait(['e2e4']);
      expect(tester.moves, 'e4 e5');
    });

    testWidgets('only if there is a Stockfish to judge it', (tester) async {
      await tester.startPlaying(
        downloads: FakeDownloads({Download.maia}),
        from: _atMove(41),
        answers: _answers,
        switches: {botsResignProvider: true, pauseAtBlundersProvider: true},
      );
      // Nobody is asked to download it for that, either.
      await tester.playAndWait([_moves[0]]);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.container().read(engineProvider.exists), isFalse);
      await tester.tapAndSettle(find.byTooltip('More'));
      expect(find.text('Stockfish has to judge it'), findsOneWidget);
      await tester.tapAndSettle(find.text('Offer a draw'));
      expect(find.byType(AlertDialog), findsNothing);
    });
  });

  group('an opponent that resigns', () {
    Future<void> start(
      WidgetTester tester, {
      Opponent opponent = const MaiaOpponent(1500),
      Position from = Chess.initial,
    }) => tester.startPlaying(
      opponent: opponent,
      from: from,
      answers: _answers,
      switches: {botsResignProvider: true},
    );

    testWidgets('does it when the user was winning for three turns', (tester) async {
      await start(tester);
      for (final move in _moves.take(2)) {
        await tester.judge('cp 1400');
        await tester.playAndWait([move]);
      }
      await tester.judge('mate 9');
      await tester.tapMoves([_moves[2]]);
      // It looks at the last move, too.
      await tester.judge('cp -1500');
      await tester.letOpponentMove();
      expect(find.text('You won!'), findsOneWidget);
      expect(find.text('Your opponent resigned'), findsOneWidget);
      expect(tester.game.end, (reason: EndReason.resignation, winner: Side.white));
      expect(tester.game.line.moves, hasLength(5));
      expect(tester.library.state.single.result, '1-0');
    });

    testWidgets('plays on from a position that was lost from the beginning', (tester) async {
      // Somebody wants to practise how to win it.
      await start(tester, from: _atMove(1));
      for (final move in _moves.take(5)) {
        await tester.judge('cp 1400');
        await tester.playAndWait([move]);
      }
      expect(tester.game.end, isNull);
      expect(tester.game.line.moves, hasLength(10));
      await tester.stopPlaying();

      await start(tester, from: _atMove(1));
      await tester.judge('cp 900');
      await tester.playAndWait([_moves[0]]);
      for (final move in _moves.skip(1).take(2)) {
        await tester.judge('cp 1400');
        await tester.playAndWait([move]);
      }
      await tester.judge('cp 1400');
      await tester.tapMoves([_moves[3]]);
      await tester.judge('cp -1400');
      await tester.letOpponentMove();
      expect(tester.game.end, (reason: EndReason.resignation, winner: Side.white));
    });

    testWidgets('plays on after a move that throws the win away', (tester) async {
      await start(tester);
      for (final move in _moves.take(2)) {
        await tester.judge('cp 1400');
        await tester.playAndWait([move]);
      }
      await tester.judge('cp 1400');
      await tester.tapMoves([_moves[2]]);
      await tester.judge('cp 0');
      await tester.letOpponentMove();
      expect(tester.game.end, isNull);
      expect(tester.game.line.moves, hasLength(6));
    });

    testWidgets('does not ask again what the coach has found out', (tester) async {
      await tester.startPlaying(
        answers: _answers,
        hasFeedback: true,
        switches: {botsResignProvider: true},
      );
      for (final move in _moves.take(3)) {
        await tester.judge('cp 1400', best: move);
        await tester.playAndWait([move]);
      }
      expect(tester.game.end, (reason: EndReason.resignation, winner: Side.white));
      expect(tester.questions, 3);
    });

    testWidgets('does nothing while the coach has stopped the game', (tester) async {
      await tester.startPlaying(
        answers: _answers,
        switches: {botsResignProvider: true, pauseAtBlundersProvider: true},
      );
      for (final move in _moves.take(2)) {
        await tester.judge('cp 1400', best: move);
        await tester.playAndWait([move]);
      }
      await tester.judge('cp 1400', best: 'c2c4');
      await tester.tapMoves([_moves[2]]);
      await tester.judge('cp 0', best: 'c7c6');
      await tester.letOpponentMove();
      expect((tester.game.isPaused, tester.game.end), (true, null));
      await tester.tapAndSettle(find.byTooltip('More'));
      final offer = tester.widget<MenuItemButton>(
        find.widgetWithText(MenuItemButton, 'Offer a draw'),
      );
      expect(offer.onPressed, isNull);
      await tester.tapAt(Offset.zero);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.byTooltip('Play on'));
      await tester.letOpponentMove();
      expect(tester.game.end, isNull);
      expect(tester.game.line.moves, hasLength(6));
    });

    testWidgets('forgets what the user has taken back', (tester) async {
      await start(tester);
      for (final move in _moves.take(2)) {
        await tester.judge('cp 1400');
        await tester.playAndWait([move]);
      }
      await tester.judge('cp 1400');
      await tester.tapAndSettle(find.byTooltip('Take back'));
      // How it stood there is still known.
      expect(engine.isSearching, isFalse);
      maia.moves.insert(0, _answers[1]);
      await tester.playAndWait([_moves[1]]);
      expect(tester.game.end, isNull);
      expect(tester.game.line.moves, hasLength(4));
    });

    testWidgets('can be Stockfish, which has to do one thing after the other', (tester) async {
      await start(tester, opponent: const StockfishOpponent(3));
      // The user is faster than the judge.
      await tester.tapMoves([_moves[0]]);
      await tester.pump(const Duration(seconds: 1));
      expect(engine.go, isNot(contains('depth 14')));
      final asked = engine.commands.length;
      await tester.pump(const Duration(seconds: 1));
      expect(engine.commands, hasLength(asked));
      engine
        ..report(5, ['cp 0 pv a7a6'])
        ..finish('a7a6');
      await tester.letOpponentMove();
      expect(tester.game.line.moves, hasLength(2));
    });

    testWidgets('is only for those who want it', (tester) async {
      await tester.startPlaying(from: _atMove(1), answers: _answers);
      await tester.playAndWait(_moves.take(4).toList());
      expect(tester.container().read(engineProvider.exists), isFalse);
    });
  });
}
