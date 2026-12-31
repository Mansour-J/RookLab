// Which player the user is: asked when one is added, and where a page needs their games.
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/player_table.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/training.dart';

import '../support/app.dart';
import '../support/games.dart';
import '../support/web.dart';

extension on WidgetTester {
  PlayerRow? player(String name, {GameSite site = GameSite.lichess}) =>
      container().read(playersProvider).find(site, name);

  int get mistakes => container().read(trainingProvider).reviews(TrainingKind.mistake).length;

  /// Asks for a player in the dialog that is open.
  Future<void> answer(String name, {String? whose}) async {
    await enterText(find.byType(TextField), name);
    if (whose != null) await tapAndSettle(find.text(whose));
    await tapAndSettle(find.widgetWithText(FilledButton, 'Add'));
  }

  /// Adds an analysed game with two mistakes of [name], who played Black in it on Lichess.
  void addGameOf(String name, {int number = 1}) {
    final game = readGame(
      operaGame
          .replaceFirst('Duke Karl / Count Isouard', name)
          .replaceFirst('[Result', '[Site "https://lichess.org/opera${100 + number}"]\n[Result'),
    ).game;
    final [(:id, isNew: _)] = library.add([game]);
    library.setAnalysis(id, game, GameAnalysis.read(operaAnalysis));
  }
}

void main() {
  void addSite(String name) => web.pages['https://lichess.org/api/games/user/$name'] = [
    lichessGame(id: 'aaaaaaaa', white: name),
    lichessGame(id: 'bbbbbbbb', white: 'Cleo', black: name),
  ].join('\n');

  group('adding a player', () {
    testWidgets('asks whose games they are, and thinks of the user first', (tester) async {
      await tester.startApp(onBoard: false);
      addSite('ada');
      await tester.openScreen('Games');
      await tester.tapAndSettle(find.text('Add a player'));
      expect(find.text('Whose games are these?'), findsOneWidget);
      await tester.answer('ada');
      expect(tester.player('ada')!.isUser, isTrue);
      expect(find.text('You · Lichess · Blitz 1512'), findsOneWidget);

      // Once that is known, another one is probably somebody else.
      addSite('bob');
      await tester.openAt('/games');
      await tester.tapAndSettle(find.text('Add a player'));
      await tester.answer('bob');
      expect(tester.player('bob')!.isUser, isFalse);
      // But it can be a second account.
      addSite('ada_2');
      await tester.openAt('/games');
      await tester.tapAndSettle(find.text('Add a player'));
      await tester.answer('ada_2', whose: 'Mine');
      expect(tester.player('ada_2')!.isUser, isTrue);
      expect(tester.player('ada')!.isUser, isTrue);
    });

    testWidgets('marks nobody whom the site does not know, and keeps the answer', (tester) async {
      await tester.startApp(onBoard: false);
      addSite('ada');
      await tester.openScreen('Games');
      await tester.tapAndSettle(find.text('Add a player'));
      await tester.answer('adda');
      expect(find.text('Lichess has no player called adda.'), findsOneWidget);
      expect(tester.container().read(playersProvider), isEmpty);

      await tester.tapAndSettle(find.text('Change the name'));
      await tester.answer('ada');
      expect(tester.player('adda'), isNull);
      expect(tester.player('ada')!.isUser, isTrue);
    });

    testWidgets('can say that somebody who was there before is the user', (tester) async {
      await tester.startApp(onBoard: false);
      addSite('ada');
      tester
        ..container().read(playersProvider.notifier).see(GameSite.lichess, 'ada')
        ..addGameOf('ada');
      await tester.openScreen('Games');
      await tester.tapAndSettle(find.text('Add a player'));
      await tester.answer('ada', whose: 'Mine');
      expect(tester.player('ada')!.isUser, isTrue);
      expect(tester.library.state.single.userSide, Side.black);
    });
  });

  testWidgets('“This is me” can be taken back, with all that followed from it', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    tester.container().read(playersProvider.notifier).see(GameSite.lichess, 'ada');
    for (var i = 0; i < 3; i++) {
      tester.addGameOf('ada', number: i);
    }
    // In a report the user has said that they were the opponent.
    final other = tester.addOperaGame();
    tester.library.setSide(other, Side.white);
    await tester.openAt('/games');
    Future<void> press() async {
      await tester.tapAndSettle(find.byTooltip('More: ada').first);
      await tester.tapAndSettle(find.widgetWithText(CheckboxMenuButton, 'This is me'));
    }

    final before = tester.mistakes;
    await press();
    expect(tester.library.state.where((it) => it.userSide == Side.black), hasLength(3));
    expect(tester.mistakes, before + 6);

    await press();
    expect(tester.player('ada')!.isUser, isFalse);
    expect(tester.library.state.where((it) => it.userSide == Side.black), isEmpty);
    expect(tester.library.row(other)!.userSide, Side.white);
    expect(tester.mistakes, before);
  });

  const insights = '/training/games/insights';
  for (final (page, path, analyse) in [
    ('Learn from your own games', '/training/games', 'Analyse 3 games'),
    ('What your games say', insights, '3 games not analysed'),
  ]) {
    group('the page “$page”', () {
      testWidgets('lists the players that the user could be', (tester) async {
        await tester.startApp(onBoard: false);
        tester
          ..container().read(playersProvider.notifier).see(GameSite.lichess, 'ada')
          ..addGameOf('ada');
        await tester.openAt(path);
        expect(find.text('Which of these is you?'), findsOneWidget);
        await tester.tapAndSettle(find.text('ada'));
        expect(tester.player('ada')!.isUser, isTrue);
        expect(tester.mistakes, 2);
        expect(find.text('Which of these is you?'), findsNothing);
      });

      testWidgets('lists the names in files, the most frequent ones first', (tester) async {
        await tester.startApp(onBoard: false);
        tester.library.add([
          for (final (white, black) in [
            ('Ada', 'Bob'),
            ('Cleo', 'ada'),
            ('Ada', 'Cleo'),
            ('?', 'Dan'),
            ('Eve', 'Finn'),
            ('Gus', 'Hal'),
          ])
            readGame('[White "$white"]\n[Black "$black"]\n\n1. e4 *').game,
        ]);
        await tester.openAt(path);
        expect(find.text('?'), findsNothing);
        expect(find.byType(ListTile), findsNWidgets(5));
        expect(
          tester.getTopLeft(find.text('Ada')).dy,
          lessThan(tester.getTopLeft(find.text('Cleo')).dy),
        );
        await tester.tapAndSettle(find.text('Ada'));
        expect(tester.library.state.map((it) => it.userSide).nonNulls, [
          Side.white,
          Side.black,
          Side.white,
        ]);
        // They are not analysed yet, so that is what comes next.
        expect(find.text(analyse), findsOneWidget);
      });
    });
  }

  // On the page about the own games, there is a field for the name instead.
  testWidgets('the insights ask for a player if there is nobody', (tester) async {
    await tester.startApp(onBoard: false);
    addSite('ada');
    await tester.openAt(insights);
    expect(find.text('Which of these is you?'), findsNothing);
    await tester.tapAndSettle(find.text('Add yourself'));
    await tester.answer('ada');
    expect(tester.player('ada')!.isUser, isTrue);

    // Its games were loaded already, so they can be analysed from there.
    await tester.openAt(insights);
    await tester.tap(find.textContaining('Analyse'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Analysing. '), findsOneWidget);
    expect(tester.library.state, hasLength(2));
  });

  testWidgets('the insights lead to somebody else than those', (tester) async {
    await tester.startApp(onBoard: false);
    tester.container().read(playersProvider.notifier).see(GameSite.lichess, 'magnus');
    await tester.openAt(insights);
    await tester.tapAndSettle(find.text('Somebody else'));
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tapAndSettle(find.text('Cancel'));
    expect(tester.player('magnus')!.isUser, isFalse);
  });
}
