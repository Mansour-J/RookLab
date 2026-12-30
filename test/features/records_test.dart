import 'package:dartchess/dartchess.dart' show Chess, Position, Setup, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/library/bot_records.dart';

import '../support/app.dart';
import '../support/games.dart';
import '../support/play.dart';

void main() {
  /// Plays [moves] against the [opponent], and resigns unless that was mate.
  Future<void> playGame(
    WidgetTester tester, {
    Opponent opponent = const MaiaOpponent(1500),
    Side side = Side.white,
    List<String> moves = const ['e2e4'],
    List<String> answers = const ['e7e5'],
    Position from = Chess.initial,
  }) async {
    await tester.startPlaying(opponent: opponent, side: side, answers: answers, from: from);
    if (from.turn != side) await tester.letOpponentMove();
    await tester.playAndWait(moves);
    tester.play.resign();
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.byTooltip('New game'));
  }

  Map<String, String> records(WidgetTester tester) => tester
      .container()
      .read(botRecordsProvider)
      .map((name, it) => MapEntry(name, '${it.won} ${it.drawn} ${it.lost}'));

  testWidgets('each opponent has a record, and so has each strength', (tester) async {
    await playGame(tester);
    await playGame(
      tester,
      side: Side.black,
      moves: ['e7e5', 'd8h4'],
      answers: ['f2f3', 'g2g4', 'a2a3'],
    );
    await playGame(tester, opponent: const CharacterOpponent(Character.comet, 1500));
    expect(records(tester), {'Comet 1500': '0 0 1', 'Maia 1500': '1 0 1'});

    await tester.choose(opponentChoices.maiaRating, 1500);
    expect(find.text('Your record: 1 won, 0 drawn, 1 lost'), findsOneWidget);
    await tester.choose(opponentChoices.maiaRating, 1600);
    expect(find.text('No finished games yet'), findsOneWidget);
  });

  testWidgets('there is none before the first game', (tester) async {
    await tester.startApp();
    await tester.openScreen('Play');
    expect(find.textContaining('Your record'), findsNothing);
    expect(find.text('No finished games yet'), findsNothing);
  });

  testWidgets('some games do not count', (tester) async {
    // One that hardly began.
    await playGame(tester, moves: []);
    // One without a result.
    await tester.startPlaying(answers: ['e7e5']);
    await tester.playAndWait(['e2e4']);
    await tester.stopPlaying();
    // One from a position that somebody has set up.
    await playGame(
      tester,
      from: Chess.fromSetup(Setup.parseFen('4k3/8/8/8/8/8/4P3/4K3 w - - 0 1')),
      answers: ['e8e7'],
    );
    expect(tester.library.state, hasLength(2));
    expect(records(tester), isEmpty);
    // But this is not one of those.
    await playGame(tester, from: Chess960.start(0), moves: ['a2a3'], answers: ['a7a6']);
    expect(records(tester), {'Maia 1500': '0 0 1'});
  });

  testWidgets('the same game counts twice if it was played twice', (tester) async {
    await playGame(tester);
    await playGame(tester);
    expect(tester.library.state, hasLength(1));
    expect(records(tester), {'Maia 1500': '0 0 2'});
  });

  testWidgets('a game that is deleted still counts', (tester) async {
    await playGame(tester);
    tester.library.delete(tester.library.state.single.id);
    await tester.startApp();
    expect(tester.library.state, isEmpty);
    expect(records(tester), {'Maia 1500': '0 0 1'});
  });

  testWidgets('all of them can be reset, after a question', (tester) async {
    await playGame(tester);
    await playGame(tester, opponent: const StockfishOpponent(3), moves: []);
    await playGame(tester, opponent: const CharacterOpponent(Character.echo, 900));
    await tester.choose(opponentChoices.maiaRating, 1500);
    await tester.tapAndSettle(find.textContaining('Your record: '));
    expect(find.text('Your records'), findsOneWidget);
    expect(find.text('Maia 1500'), findsOneWidget);
    expect(find.text('Echo 900'), findsOneWidget);
    expect(find.text('0 won, 0 drawn, 1 lost'), findsNWidgets(2));

    await tester.tapAndSettle(find.text('Reset all records'));
    expect(find.text('Do you want to reset all records?'), findsOneWidget);
    await tester.tapAndSettle(find.text('Cancel'));
    expect(records(tester), hasLength(2));

    await tester.tapAndSettle(find.text('Reset all records'));
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Reset all records'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('Your record'), findsNothing);
    expect(records(tester), isEmpty);
    expect(tester.library.state, hasLength(2));
  });
}
