import 'dart:convert';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/pairing.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_state.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/games.dart';

/// What the versions 1.8.0 and 1.9.0 wrote, in which every game was against the computer.
const _withoutClock =
    '{"version":1,"opponent":{"maia":1500},"side":"white","moves":["e2e4","c7c5","g1f3"],'
    '"tags":{"Event":"RookLab","Date":"2026.12.20","White":"You","Black":"Maia 1500",'
    '"TimeControl":"-"},"left":[]}';
const _withClock =
    '{"version":1,"opponent":{"character":"comet","rating":1400},"side":"black","time":[3,2],'
    '"moves":["e2e4","e7e5"],"tags":{"Event":"RookLab","Date":"2026.12.20",'
    '"White":"Comet 1400","Black":"You","TimeControl":"180+2"},'
    '"left":[[180000,180000],[182000,180000],[182000,171500]]}';
const _fromPosition =
    '{"version":1,"opponent":{"stockfish":3},"side":"white",'
    '"start":"6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1","moves":["d1d8"],'
    '"tags":{"Event":"RookLab","Date":"2026.12.20","White":"You","Black":"Stockfish level 3",'
    '"TimeControl":"-","Result":"1-0","Termination":"normal"},"left":[],'
    '"end":{"reason":"board","winner":"white"}}';

/// Since version 1.9.0 there are games without help. It wrote all others in the same way as before.
const _withoutHelp =
    '{"version":1,"opponent":{"maia":1500},"side":"white","withoutHelp":true,"time":[10,5],'
    '"moves":["e2e4","c7c5","g1f3"],"tags":{"Event":"RookLab","Date":"2026.12.29","White":"You",'
    '"Black":"Maia 1500","TimeControl":"600+5"},'
    '"left":[[600000,600000],[605000,600000],[605000,601250],[590000,601250]]}';

/// In the version after that, both sides could agree on a draw.
const _agreed =
    '{"version":1,"opponent":{"maia":1500},"side":"black","moves":["e2e4","e7e5"],'
    '"tags":{"Event":"RookLab","Date":"2026.12.30","White":"Maia 1500","Black":"You",'
    '"TimeControl":"-","Result":"1/2-1/2","Termination":"normal"},"left":[],'
    '"end":{"reason":"agreement","winner":null}}';

extension on WidgetTester {
  PlayState get game => container().read(playProvider)!;

  /// Opens the app after an update. The opponent goes on with [answer], and nobody comments on that.
  Future<void> openSaved(String text, {required String answer}) async {
    savedTexts['play.json'] = text;
    await startApp();
    maia.moves.add(answer);
    await container().read(playFeedbackProvider.notifier).select(false);
    await container().read(pauseAtBlundersProvider.notifier).select(false);
    await openScreen('Play');
    await letOpponentMove();
  }

  Future<void> letOpponentMove() async {
    await pump(const Duration(milliseconds: 700));
    await pumpAndSettle();
  }

  /// The game as it is saved now.
  Map<String, Object?> get saved => jsonDecode(savedTexts['play.json']!) as Map<String, Object?>;
}

void main() {
  group('a game that an earlier version saved', () {
    testWidgets('stops if it has too many pieces for the engine, and says why', (tester) async {
      savedTexts['play.json'] = _fromPosition
          .replaceFirst('6k1/5ppp/8/8/8/8/5PPP/3R2K1 w', '4k3/8/8/8/8/P7/PPPPPPPP/4K3 w')
          .replaceFirst('"d1d8"', '"b2b4"')
          .replaceFirst(',"end":{"reason":"board","winner":"white"}', '');
      await tester.startApp();
      await tester.openScreen('Play');
      await tester.letOpponentMove();
      expect(tester.game.hasFailed, isTrue);
      expect(find.textContaining('The computer cannot play that.'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
    });

    testWidgets('goes on where it was', (tester) async {
      await tester.openSaved(_withoutClock, answer: 'd7d6');
      expect(tester.game.line.line, 'e4 c5 Nf3 d6');
      expect(tester.orientation, Side.white);
      expect(maia.ratings, [1500]);
      expect(find.text('Your move'), findsOneWidget);
      await tester.tapMoves(['d2d4']);
      expect(tester.saved['version'], 2);
      expect(tester.saved['white'], {'person': null});
      expect(tester.saved['black'], {'maia': 1500});
      await tester.letOpponentMove();
    });

    testWidgets('has its clock, and the side of the user', (tester) async {
      await tester.openSaved(_withClock, answer: 'd1h5');
      expect(tester.game.setup.side, Side.black);
      expect(tester.orientation, Side.black);
      expect(find.text('Comet 1400'), findsOneWidget);
      expect(find.text('You'), findsOneWidget);
      expect(tester.game.line.line, 'e4 e5 Qh5');
      // Two seconds more for each move, less what it took. The other clock was at 171.5 seconds.
      expect(tester.game.setup.timeControl, const TimeControl(3, 2));
      expect(tester.game.times.last.white.inSeconds, 183);
      expect(tester.game.times.last.black, const Duration(milliseconds: 171500));
      expect(find.text('3:04'), findsOneWidget);
      tester.container().read(playProvider.notifier).close();
      await tester.pumpAndSettle();
      // It is kept as a game of the user.
      expect(tester.library.state.single.side, 'black');
    });

    testWidgets('is over if it was', (tester) async {
      await tester.openSaved(_fromPosition, answer: 'd1d7');
      expect(find.text('You won!'), findsOneWidget);
      expect(find.text('Checkmate'), findsOneWidget);
      expect(tester.game.setup.opponent?.name, 'Stockfish level 3');
      await tester.tapAndSettle(find.text('Rematch'));
      expect(tester.game.setup.side, Side.black);
      engine.finish();
      await tester.letOpponentMove();
      expect(tester.game.line.line, 'e4');
    });
  });

  testWidgets('a draw by agreement stays one', (tester) async {
    await tester.openSaved(_agreed, answer: 'g1f3');
    expect(find.text('By agreement'), findsOneWidget);
    expect(tester.game.line.line, 'e4 e5');
    expect(tester.game.end, (reason: EndReason.agreement, winner: null));
  });

  group('a game that version 1.9.0 saved', () {
    testWidgets('stays one without help', (tester) async {
      await tester.openSaved(_withoutHelp, answer: 'd7d6');
      expect(tester.game.line.line, 'e4 c5 Nf3 d6');
      expect(tester.game.setup.hasHelp, isFalse);
      expect(find.text('Without help'), findsOneWidget);
      expect(find.byTooltip('Take back'), findsNothing);
      expect(tester.game.times.last.white, const Duration(seconds: 590));
      await tester.tapMoves(['d2d4']);
      expect(tester.saved['version'], 2);
      expect(tester.saved['withoutHelp'], true);
      expect(tester.saved['black'], {'maia': 1500});
      await tester.letOpponentMove();
      // It is still one after the next start of the app.
      await tester.startApp();
      await tester.openScreen('Play');
      expect(find.text('Without help'), findsOneWidget);
      await tester.letOpponentMove();
      tester.container().read(playProvider.notifier).close();
      await tester.pumpAndSettle();
    });

    testWidgets('still pauses at a blunder', (tester) async {
      savedTexts['play.json'] = _withoutClock;
      await tester.startApp();
      maia.moves.add('d7d6');
      await tester.openScreen('Play');
      // The engine looks at the position before the last move, and at the one after it.
      engine
        ..report(14, ['cp 20 pv b1c3 b8c6'])
        ..finish('b1c3');
      await tester.pumpAndSettle();
      engine
        ..report(14, ['cp 700 pv d7d6'])
        ..finish('d7d6');
      await tester.letOpponentMove();
      expect(tester.game.isPaused, isTrue);
      expect(tester.game.line.line, 'e4 c5 Nf3');
      await tester.tapAndSettle(find.byTooltip('Play on'));
      await tester.letOpponentMove();
      expect(tester.game.line.line, 'e4 c5 Nf3 d6');
    });
  });

  test('a game is found again as it was, whoever plays it', () {
    const clock = TimeControl(3, 2);
    final game = Game(Chess960.start(77)).playAll(['e2e4']);
    for (final state in [
      PlayState(
        setup: const GameSetup.between(
          white: Person('Zoë "the Fork" O’Neill \\ 王'),
          black: Person(),
          timeControl: clock,
        ),
        game: game,
        times: [
          (white: const Duration(minutes: 3), black: const Duration(minutes: 3)),
          (white: const Duration(minutes: 2), black: const Duration(minutes: 3)),
        ],
        end: (reason: EndReason.agreement, winner: null),
      ),
      PlayState(
        setup: const GameSetup.between(
          white: MaiaOpponent(1500),
          black: StockfishOpponent(2),
          timeControl: null,
        ),
        game: game,
        times: const [],
        pace: Pace.paused,
      ),
      PlayState(
        setup: const GameSetup.between(
          white: StockfishOpponent(1),
          black: StockfishOpponent(8),
          timeControl: null,
        ),
        game: game,
        times: const [],
        end: (reason: EndReason.tooLong, winner: null),
      ),
    ]) {
      final text = writePlay(state);
      final found = readPlay(text)!;
      expect(writePlay(found), text);
      expect(
        (found.setup.pairing, found.pace, found.end),
        (state.setup.pairing, state.pace, state.end),
      );
      if (state.setup.white case Person(:final name)) {
        expect((found.setup.white as Person).name, name);
      }
    }
  });

  test('one step of a bot is not repeated after the app was closed', () {
    final state = PlayState(
      setup: const GameSetup.between(
        white: MaiaOpponent(1500),
        black: MaiaOpponent(1100),
        timeControl: null,
      ),
      game: Game(),
      times: const [],
      pace: Pace.step,
    );
    expect(readPlay(writePlay(state))!.pace, Pace.paused);
  });

  test('a player that does not exist is not one', () {
    for (final player in const ['{"person": 7}', '{"stockfish": 0}', 'null']) {
      expect(
        () => readPlay('{"version": 2, "white": {"person": null}, "black": $player, "moves": []}'),
        throwsFormatException,
        reason: player,
      );
    }
  });
}
