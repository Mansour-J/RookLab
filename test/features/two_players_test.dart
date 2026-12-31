import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/pairing.dart';
import 'package:rooklab/features/play/people_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_setup.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/features/play/player_names.dart';
import 'package:rooklab/features/play/turning.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/notation/score_tile.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/downloads.dart';
import '../support/engine.dart';
import '../support/games.dart';

extension on WidgetTester {
  PlayController get play => container().read(playProvider.notifier);
  PlayState get game => container().read(playProvider)!;

  Finder get names => find.byType(TextField);
  Finder get playButton => startGameButton;

  /// Opens the page on which two people get ready.
  Future<void> openPeople({Size screen = Screens.phone}) async {
    await startApp(screen: screen);
    await openScreen('Play');
    await tapAndSettle(find.text('Two players'));
  }

  /// Lets two people start a game, without going through all the choices.
  Future<void> startPeople({
    Person white = const Person('Ada'),
    Person black = const Person('Charles'),
    TimeControl? timeControl,
    Turning turning = Turning.nothing,
    Position from = Chess.initial,
    Size screen = Screens.phone,
  }) async {
    await openPeople(screen: screen);
    await container().read(turningProvider.notifier).select(turning);
    play.start(
      GameSetup.between(white: white, black: black, timeControl: timeControl),
      userName: 'You',
      from: from,
    );
    await pumpAndSettle();
  }

  /// Stops the clock, because a test may not leave a timer behind.
  Future<void> endGame() async {
    play.close();
    await pumpAndSettle();
  }

  double topOf(String name) => getTopLeft(find.text(name)).dy;
}

void main() {
  group('before the game', () {
    testWidgets('two people say who they are, and play until mate', (tester) async {
      await tester.openPeople();
      await tester.enterText(tester.names.first, '  Ada \t Lovelace ');
      await tester.enterText(tester.names.last, 'Charles "the Engine" Babbage');
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Start a game for two players'));
      expect(find.text('Ada Lovelace'), findsOneWidget);
      expect(find.text('Charles "the Engine" Babbage'), findsOneWidget);
      expect(find.text('White to move'), findsOneWidget);
      // Whoever sits at the device moves for both.
      await tester.tapMoves(['f2f3', 'e7e5', 'g2g4']);
      expect(find.text('Black to move'), findsOneWidget);
      sounds.takePlayed();
      await tester.tapMoves(['d8h4']);
      expect(find.text('Black wins'), findsOneWidget);
      expect(find.text('Checkmate'), findsOneWidget);
      // Whoever won may be glad.
      expect(sounds.takePlayed(), contains('wood/victory'));
      expect(maia.ratings, isEmpty);

      final row = tester.library.state.single;
      expect((row.white, row.black), ('Ada Lovelace', 'Charles "the Engine" Babbage'));
      expect((row.side, row.result), (null, '0-1'));
      // The names survive the way through a file.
      final tags = readGame(tester.library.pgnOf(row.id)!).game.tags;
      expect(tags['Black'], 'Charles "the Engine" Babbage');
    });

    testWidgets('the names are kept, can change places, and can be left out', (tester) async {
      await tester.openPeople();
      await tester.enterText(tester.names.first, 'Ada');
      await tester.tapAndSettle(find.byTooltip('Swap the names'));
      String text(Finder field) => tester.widget<TextField>(field).controller!.text;
      expect((text(tester.names.first), text(tester.names.last)), ('', 'Ada'));

      await tester.startApp();
      await tester.openScreen('Play');
      expect(find.byType(PeopleSetup), findsOneWidget);
      expect((text(tester.names.first), text(tester.names.last)), ('', 'Ada'));
      await tester.tapAndSettle(tester.playButton);
      expect(find.text('Ada'), findsOneWidget);
      // Whoever has no name is called like their side.
      expect(find.text('White'), findsOneWidget);
      expect(tester.game.game.tags.containsKey('White'), isFalse);
      expect(tester.game.game.tags['Black'], 'Ada');
    });

    testWidgets('a name can be very long', (tester) async {
      await tester.openPeople(screen: Screens.smallPhone);
      await tester.enterText(tester.names.first, 'Ada ' * 40);
      expect(tester.widget<TextField>(tester.names.first).controller!.text, hasLength(40));
      await tester.tapAndSettle(tester.playButton);
      await tester.chooseFromMenu('Resign');
      expect(tester.takeException(), isNull);
      await tester.tapAndSettle(find.text('Keep playing'));
      expect(tester.game.end, isNull);
    });

    test('a name is one line, or none', () {
      expect(personCalled(' \n\t ').name, isNull);
      expect(personCalled('Ada\r\n[Result "1-0"]').name, 'Ada [Result "1-0"]');
      expect(personCalled('Zoë\u0000 王').name, 'Zoë 王');
    });

    testWidgets('they can play Chess960, and the rematch has the same start', (tester) async {
      await tester.openPeople(screen: Screens.tablet);
      await tester.enterText(tester.names.first, 'Ada');
      await tester.enterText(tester.names.last, 'Charles');
      await tester.tapAndSettle(find.text('Chess960'));
      await tester.tapAndSettle(tester.playButton);
      final start = tester.game.line.start.position.fen;
      expect(tester.game.line.start.position.board.pawns.size, 16);
      tester.play.resign();
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Rematch'));
      expect(tester.game.line.start.position.fen, start);
      expect(tester.game.end, isNull);
      // The names go along with the people.
      expect(tester.game.game.tags['White'], 'Charles');
      expect(tester.topOf('Ada'), lessThan(tester.topOf('Charles')));
    });

    testWidgets('they can start from a position, whoever has to move', (tester) async {
      await tester.startPeople();
      await tester.tapMoves(['e2e4', 'e7e5']);
      tester
          .container()
          .read(playStartProvider.notifier)
          .select(positionFrom('6k1/5ppp/8/8/8/8/5PPP/3R2K1 b - - 0 1'), Side.black);
      await tester.pumpAndSettle();
      expect(find.text('Black to move'), findsOneWidget);
      expect(find.textContaining('This ends the game that you are playing now'), findsOneWidget);
      expect(find.text('Chess960'), findsNothing);
      await tester.tapAndSettle(find.byTooltip('Cancel'));
      expect(tester.game.line.line, 'e4 e5');

      tester
          .container()
          .read(playStartProvider.notifier)
          .select(positionFrom('6k1/5ppp/8/8/8/8/5PPP/3R2K1 b - - 0 1'), Side.black);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(tester.playButton);
      expect(tester.orientation, Side.white);
      await tester.tapMoves(['h7h6']);
      expect(tester.game.line.line, 'h6');
      // The game before this one is in the library.
      expect(tester.library.state, hasLength(1));
    });

    testWidgets('nothing has to be downloaded for them', (tester) async {
      await tester.startApp(downloads: FakeDownloads());
      await tester.openScreen('Play');
      await tester.tapAndSettle(find.text('Two players'));
      await tester.tapAndSettle(tester.playButton);
      await tester.tapMoves(['e2e4', 'e7e5']);
      expect(find.byType(AlertDialog), findsNothing);
      expect(tester.game.line.line, 'e4 e5');
      expect(tester.game.setup.downloads, isNot(contains(Download.stockfish)));
    });

    testWidgets('the choice of who plays keeps the focus of the keyboard', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await tester.openScreen('Play');
      final bar = find.text('Two players');
      Focus.of(tester.element(bar)).requestFocus();
      await tester.pump();
      await tester.pressKey(LogicalKeyboardKey.enter);
      expect(find.byType(PeopleSetup), findsOneWidget);
      expect(Focus.of(tester.element(bar)).hasPrimaryFocus, isTrue);
      await tester.pressKey(LogicalKeyboardKey.tab);
      await tester.pressKey(LogicalKeyboardKey.enter);
      expect(tester.container().read(pairingProvider), Pairing.bots);
    }, variant: windows);
  });

  group('during the game', () {
    testWidgets('the engine keeps out of it, whatever help the user wants', (tester) async {
      // If the app starts one, it takes the place of this one.
      final none = engine = FakeEngine();
      await tester.startPeople();
      for (final setting in [
        playFeedbackProvider,
        pauseAtBlundersProvider,
        pauseAtMistakesProvider,
        explainMovesProvider,
        judgeOpponentProvider,
        playEvaluationBarProvider,
        playEvaluationNumberProvider,
        matchBarProvider,
      ]) {
        await tester.container().read(setting.notifier).select(true);
      }
      await tester.pumpAndSettle();
      // The first move is a bad one.
      await tester.tapMoves(['f2f3', 'e7e5']);
      expect(tester.game.isPaused, isFalse);
      expect(find.byType(EvaluationBar), findsNothing);
      expect(find.byType(ScoreTile), findsNothing);
      expect(find.byTooltip('Hint'), findsNothing);
      await tester.play.giveHint();
      await tester.pumpAndSettle();
      expect(tester.game.hintStep, isNull);
      expect(tester.game.review, isNull);
      expect(find.text('Black to move'), findsNothing);
      expect(find.text('White to move'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('More'));
      expect(find.text('Comment on my moves'), findsNothing);
      expect(find.text('While you play'), findsNothing);
      await tester.pressKey(LogicalKeyboardKey.escape);
      // Coming back from elsewhere, and taking back, are other reasons to think.
      await tester.openScreen('Settings');
      await tester.openScreen('Play');
      await tester.tapAndSettle(find.byTooltip('Take back'));
      expect(engine, same(none));
    });

    testWidgets('they can take back, even if the user wants no help against the computer', (
      tester,
    ) async {
      await tester.openPeople();
      await tester.container().read(withoutHelpProvider.notifier).select(true);
      await tester.pumpAndSettle();
      expect(find.text('Without help'), findsNothing);
      await tester.tapAndSettle(tester.playButton);
      await tester.tapMoves(['e2e4', 'e7e5']);
      expect(find.text('Without help'), findsNothing);
      await tester.tapAndSettle(find.byTooltip('Take back'));
      expect(tester.game.line.line, 'e4');
    });

    testWidgets('one move at a time can be taken back, with its time', (tester) async {
      await tester.startPeople(timeControl: const TimeControl(5, 0));
      await tester.tapMoves(['e2e4']);
      await tester.pump(const Duration(seconds: 30));
      await tester.tapMoves(['e7e5']);
      expect(tester.play.timeLeft(Side.black).inSeconds, lessThan(271));
      await tester.tapAndSettle(find.byTooltip('Take back'));
      expect(tester.game.line.line, 'e4');
      expect(tester.play.timeLeft(Side.black).inSeconds, greaterThan(290));
      await tester.tapAndSettle(find.byTooltip('Take back'));
      expect(tester.game.line.line, '');
      await tester.endGame();
    });

    testWidgets('it asks who resigns', (tester) async {
      await tester.startPeople();
      await tester.tapMoves(['e2e4', 'e7e5']);
      await tester.chooseFromMenu('Resign');
      expect(find.text('Who resigns?'), findsOneWidget);
      // It would be the turn of White.
      await tester.tapAndSettle(find.widgetWithText(ListTile, 'Charles'));
      expect(find.text('White wins'), findsOneWidget);
      expect(find.text('Black resigned'), findsOneWidget);
      expect(tester.library.state.single.result, '1-0');
    });

    testWidgets('they can agree on a draw', (tester) async {
      await tester.startPeople();
      await tester.tapMoves(['e2e4', 'e7e5']);
      sounds.takePlayed();
      await tester.chooseFromMenu('Agree on a draw');
      expect(find.text('Do you both want a draw?'), findsOneWidget);
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Agree on a draw'));
      expect(find.text('Draw'), findsOneWidget);
      expect(find.text('By agreement'), findsOneWidget);
      expect(sounds.takePlayed(), ['wood/draw']);
      expect(tester.game.game.tags['Termination'], 'normal');
      // It is over, whatever else happens.
      tester.play
        ..agreeOnDraw()
        ..resign(Side.white);
      expect(tester.game.end, (reason: EndReason.agreement, winner: null));
      expect(tester.library.state, hasLength(1));
      await tester.startApp();
      await tester.openScreen('Play');
      expect(find.text('By agreement'), findsOneWidget);
    });

    testWidgets('whoever has to move can claim a draw', (tester) async {
      await tester.startPeople();
      await tester.tapMoves([...knightsOutAndBack, ...knightsOutAndBack]);
      expect(find.text('White can claim a draw'), findsOneWidget);
      await tester.tapMoves(['g1f3', 'g8f6', 'f3g1']);
      expect(find.text('Black can claim a draw'), findsOneWidget);
      await tester.chooseFromMenu('Claim a draw');
      expect(find.text('Draw'), findsOneWidget);
      expect(find.text('Threefold repetition'), findsOneWidget);
    });

    testWidgets('the clock runs out for whoever has to move', (tester) async {
      await tester.startPeople(timeControl: const TimeControl(1, 0));
      await tester.tapMoves(['e2e4', 'e7e5']);
      await tester.pump(const Duration(seconds: 61));
      await tester.pumpAndSettle();
      expect(find.text('Black wins'), findsOneWidget);
      expect(find.text('The time of White is up'), findsOneWidget);
    });

    testWidgets('it stands still while the app is away, and goes on after a restart', (
      tester,
    ) async {
      await tester.startPeople(timeControl: const TimeControl(3, 0));
      await tester.tapMoves(['e2e4', 'e7e5']);
      await tester.openScreen('Settings');
      await tester.pump(const Duration(minutes: 5));
      expect(tester.game.end, isNull);
      await tester.startApp();
      await tester.openScreen('Play');
      expect(find.text('Ada'), findsOneWidget);
      expect(find.text('White to move'), findsOneWidget);
      await tester.tapMoves(['g1f3']);
      expect(tester.game.line.line, 'e4 e5 Nf3');
      await tester.endGame();
    });

    testWidgets('a new game asks first, and leads back to the two', (tester) async {
      await tester.startPeople();
      await tester.tapMoves(['e2e4', 'e7e5']);
      await tester.chooseFromMenu('New game');
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'New game'));
      expect(find.byType(PeopleSetup), findsOneWidget);
      expect(tester.library.state.single.result, '*');
    });

    testWidgets('it can be analysed, without a side for the user', (tester) async {
      await tester.startPeople();
      await tester.tapMoves(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
      await tester.tapAndSettle(find.text('Analyse'));
      expect(find.byType(ReportScreen), findsOneWidget);
      expect(tester.library.state.single.side, isNull);
      expect(find.textContaining('Ada'), findsWidgets);
    });
  });

  testWidgets('a link to a game against the computer leads there', (tester) async {
    await tester.openPeople();
    await tester.openAt('/board/editor');
    final link = find.text('Play against the computer');
    await tester.ensureVisible(link);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(link);
    expect(find.byType(PlaySetup), findsOneWidget);
    expect(find.text('You make the first move.'), findsOneWidget);
  });
}
