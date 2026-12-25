import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/online/online_game.dart';

import '../support/app.dart';
import '../support/games.dart';
import '../support/web.dart';

void main() {
  const lichess = 'https://lichess.org/api/games/user/ada';

  Future<void> findPlayer(WidgetTester tester, String name, {String site = 'Lichess'}) async {
    await tester.openScreen('Games');
    final button = find.byTooltip('Games from Lichess or Chess.com');
    await tester.tapAndSettle(
      button.evaluate().isEmpty ? find.text('Games from Lichess or Chess.com') : button,
    );
    await tester.tapAndSettle(find.text(site));
    await tester.enterText(find.byType(TextField), name);
    await tester.tapAndSettle(find.text('Show the games'));
  }

  void addGames() => web.pages[lichess] = [
    lichessGame(id: 'aaaaaaaa'),
    lichessGame(id: 'bbbbbbbb', white: 'Cleo', black: 'Ada', timeControl: '60+0'),
    lichessGame(id: 'cccccccc', white: 'Dan', black: 'Ada', winner: null),
  ].join('\n');

  Finder checkboxes() => find.byType(Checkbox);

  testWidgets('a game is imported and analysed when it is opened', (tester) async {
    await tester.startApp();
    addGames();
    await findPlayer(tester, 'ada');
    expect(find.text('Cleo'), findsOneWidget);
    expect(find.text('Won'), findsOneWidget);
    expect(find.text('Lost'), findsOneWidget);
    expect(find.text('Drawn'), findsOneWidget);

    await tester.tap(find.text('Cleo'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ReportScreen), findsOneWidget);
    expect(engine.isSearching, isTrue);
    expect(tester.library.state.single.link, 'https://lichess.org/bbbbbbbb');
    expect(tester.library.state.single.userSide, isNull);
  });

  testWidgets('several games are chosen with a filter, and never twice', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    addGames();
    await findPlayer(tester, 'ada');
    await tester.tapAndSettle(find.text('Any speed'));
    await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'Blitz'));
    expect(find.text('Cleo'), findsNothing);
    expect(checkboxes(), findsNWidgets(2));
    await tester.tapAndSettle(find.text('Choose all 2'));
    await tester.tap(find.text('Analyse 2 games'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2 games are being analysed'), findsOneWidget);
    expect(tester.library.state, hasLength(2));
    expect(checkboxes(), findsNothing);
    expect(find.bySemanticsLabel(RegExp('In your games')), findsNWidgets(2));
  });

  testWidgets('all chosen games are added, also when the page is left', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    web.pages[lichess] = [
      for (var i = 0; i < 45; i++) lichessGame(id: 'game${1000 + i}', black: 'Player $i'),
    ].join('\n');
    await findPlayer(tester, 'ada');
    await tester.tapAndSettle(find.text('Choose all 45'));
    await tester.tap(find.text('Analyse 45 games'));
    await tester.tap(find.byTooltip('Back to the players'));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byTooltip('Back to the games'), findsOneWidget);
    expect(tester.library.state, hasLength(45));
    expect(engine.isSearching, isTrue);
  });

  testWidgets('says whose games they are, also in the library', (tester) async {
    await tester.startApp();
    addGames();
    await findPlayer(tester, 'ada');
    // Added before anything is known about the user.
    await tester.tapAndSettle(checkboxes().first);
    await tester.tap(find.text('Analyse 1 game'));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.library.state.single.userSide, isNull);

    await tester.tap(find.text('This is me'));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.library.state.single.userSide, Side.white);
    await tester.tap(checkboxes().first);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Analyse 1 game'));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.library.state.map((it) => it.userSide), containsAll([Side.white, Side.black]));
  });

  testWidgets('players are remembered as they write themselves, until removed', (tester) async {
    await tester.startApp();
    addGames();
    await findPlayer(tester, 'ada');
    await tester.tapAndSettle(find.byTooltip('Back to the players'));
    expect(find.text('Ada'), findsOneWidget);
    await tester.startApp();
    await tester.openScreen('Games');
    await tester.tapAndSettle(find.text('Games from Lichess or Chess.com'));
    await tester.tapAndSettle(find.byTooltip('Remove Ada'));
    expect(find.text('Ada'), findsNothing);
  });

  testWidgets('the games page leads back to the players seen before', (tester) async {
    await tester.startApp();
    addGames();
    await tester.openScreen('Games');
    expect(find.byType(ActionChip), findsNothing);
    await findPlayer(tester, 'ada');
    await tester.tapAndSettle(find.byTooltip('Back to the players'));
    await tester.tapAndSettle(find.byTooltip('Back to the games'));
    // The real sites do not mind upper case.
    web.pages[lichess.replaceFirst('ada', 'Ada')] = web.pages[lichess]!;
    // There are no games in the library yet, and with games it is the same.
    expect(find.widgetWithText(ActionChip, 'Ada'), findsOneWidget);
    tester.library.add([readGame(operaGame).game]);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.widgetWithText(ActionChip, 'Ada'));
    expect(checkboxes(), findsNWidgets(3));
  });

  testWidgets('older games are loaded on request', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    const player = 'https://api.chess.com/pub/player/ada/games';
    web.pages.addAll({
      '$player/archives': jsonEncode({
        'archives': ['$player/2025/11', '$player/2025/12'],
      }),
      '$player/2025/11': jsonEncode({
        'games': [chessComGame(id: 1, black: 'Older')],
      }),
      '$player/2025/12': jsonEncode({
        'games': [chessComGame(id: 2, black: 'Newer')],
      }),
    });
    await findPlayer(tester, 'ada', site: 'Chess.com');
    expect(find.text('Newer'), findsOneWidget);
    expect(find.text('Older'), findsNothing);

    web.problem = OnlineProblem.notConnected;
    await tester.tapAndSettle(find.text('Load older games'));
    expect(find.textContaining('Chess.com cannot be reached'), findsOneWidget);
    expect(find.text('Newer'), findsOneWidget);
    web.problem = null;
    await tester.tapAndSettle(find.text('Try again'));
    expect(find.text('Older'), findsOneWidget);
    expect(find.text('Load older games'), findsNothing);
  });

  testWidgets('tells what is wrong, and asks nothing for what is no name', (tester) async {
    await tester.startApp();
    await findPlayer(tester, 'a/../b');
    expect(find.textContaining('letters, digits'), findsOneWidget);
    expect(web.asked, isEmpty);
    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.tapAndSettle(find.text('Show the games'));
    expect(find.text('Lichess has no player called nobody.'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Back to the players'));
    expect(find.text('nobody'), findsOneWidget, reason: 'only in the field');
  });

  testWidgets('nothing uses the internet before the user asks for it', (tester) async {
    await tester.startApp();
    for (final screen in ['Play', 'Games', 'Training', 'Settings', 'Board']) {
      await tester.openScreen(screen);
    }
    expect(web.asked, isEmpty);
  });
}
