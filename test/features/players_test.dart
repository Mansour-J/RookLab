import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/online/online_game.dart';

import '../support/app.dart';
import '../support/games.dart';
import '../support/web.dart';

/// A picture of a single point.
final _picture = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  const lichess = 'https://lichess.org/api/games/user/ada';

  /// Looks for somebody. As long as the user is not known, they are asked whether this is them.
  Future<void> findPlayer(
    WidgetTester tester,
    String name, {
    String site = 'Lichess',
    bool isUser = false,
  }) async {
    await tester.openScreen('Games');
    await tester.tapAndSettle(find.text('Add a player'));
    await tester.tapAndSettle(find.text(site));
    await tester.enterText(find.byType(TextField), name);
    await tester.tapAndSettle(find.text(isUser ? 'Mine' : 'Somebody else’s'));
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Add'));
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
    expect(find.text('Drawn', skipOffstage: false), findsOneWidget);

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
    await tester.tap(find.text('Analyse 2 games').last);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2 games are being analysed'), findsOneWidget);
    expect(tester.library.state, hasLength(2));
    expect(checkboxes(), findsNothing);
    expect(find.text('Lichess · 2 games kept here'), findsOneWidget);
  });

  testWidgets('the games of one result can be shown, and a choice can be dropped', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    addGames();
    await findPlayer(tester, 'ada');
    await tester.tapAndSettle(find.text('Any result'));
    await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'Lost'));
    expect(checkboxes(), findsOneWidget);
    expect(find.text('Cleo'), findsOneWidget);
    await tester.tapAndSettle(checkboxes());
    await tester.tapAndSettle(find.byTooltip('Choose none'));
    expect(tester.widget<Checkbox>(checkboxes()).value, isFalse);
    expect(find.byTooltip('Choose none'), findsNothing);
    expect(tester.library.state, isEmpty);
  });

  testWidgets('a game that cannot be read says so, and does not stop the others', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    final broken = jsonDecode(lichessGame(id: 'dddddddd', black: 'Eve')) as Map<String, dynamic>;
    web.pages[lichess] = [
      jsonEncode({...broken, 'pgn': '[FEN "nonsense"]\n\n1. e4 *'}),
      lichessGame(id: 'aaaaaaaa'),
    ].join('\n');
    await findPlayer(tester, 'ada');
    await tester.tapAndSettle(find.text('Eve'));
    expect(find.text('This game cannot be read.'), findsOneWidget);
    expect(find.byType(ReportScreen), findsNothing);

    // The message goes after a while.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Choose all 2'));
    await tester.tap(find.text('Analyse 2 games').last);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('1 game is being analysed'), findsOneWidget);
    expect(tester.library.state.single.black, 'Bob');
  });

  testWidgets('all chosen games are added, also when the page is left', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    web.pages[lichess] = [
      for (var i = 0; i < 45; i++) lichessGame(id: 'game${1000 + i}', black: 'Player $i'),
    ].join('\n');
    await findPlayer(tester, 'ada');
    await tester.tapAndSettle(find.text('Choose all 45'));
    await tester.tap(find.text('Analyse 45 games'));
    await tester.tap(find.text('Training'));
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.text('45 games, 0 analysed'), findsNothing, reason: 'the page is not the profile');
    expect(tester.library.state, hasLength(45));
    expect(engine.isSearching, isTrue);
  });

  testWidgets('no message is in front of the button that a choice brings', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    final broken = jsonDecode(lichessGame(id: 'dddddddd', black: 'Eve')) as Map<String, dynamic>;
    web.pages[lichess] = [
      jsonEncode({...broken, 'pgn': '[FEN "nonsense"]\n\n1. e4 *'}),
      lichessGame(id: 'aaaaaaaa'),
    ].join('\n');
    await findPlayer(tester, 'ada');
    await tester.tapAndSettle(find.text('Eve'));
    expect(find.text('This game cannot be read.'), findsOneWidget);
    await tester.tapAndSettle(find.text('Choose all 2'));
    expect(find.text('This game cannot be read.'), findsNothing);
  });

  testWidgets('says whose games they are, also in the library', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    addGames();
    await findPlayer(tester, 'ada');
    // Added before anything is known about the user.
    await tester.tapAndSettle(checkboxes().first);
    await tester.tap(find.text('Analyse 1 game').last);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.library.state.single.userSide, isNull);

    await tester.tap(find.text('This is me'));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.library.state.single.userSide, Side.white);
    await tester.tap(checkboxes().first);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Analyse 1 game').last);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.library.state.map((it) => it.userSide), containsAll([Side.white, Side.black]));
  });

  testWidgets('players are remembered as they write themselves, until removed', (tester) async {
    await tester.startApp();
    addGames();
    await findPlayer(tester, 'ada');
    await tester.tapAndSettle(find.text('This is me'));
    await tester.tapAndSettle(find.byTooltip('Back to Games'));
    expect(find.text('Ada'), findsOneWidget);
    await tester.startApp();
    await tester.openScreen('Games');
    expect(find.text('Lichess · You'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('More: Ada'));
    await tester.tapAndSettle(find.text('Remove Ada'));
    expect(find.text('Ada'), findsNothing);
    expect(find.text('Ada was removed'), findsOneWidget);

    // It may have been a slip.
    await tester.tapAndSettle(find.text('Undo'));
    expect(find.text('Ada'), findsOneWidget);
    expect(find.text('Lichess · You'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('More: Ada'));
    await tester.tapAndSettle(find.text('Remove Ada'));
    await tester.startApp();
    await tester.openScreen('Games');
    expect(find.text('Ada'), findsNothing);
  });

  testWidgets('the first page has the players, and what belongs to none of them', (tester) async {
    await tester.startApp();
    addGames();
    await findPlayer(tester, 'ada');
    await tester.tapAndSettle(find.byTooltip('Back to Games'));
    tester.library.add([readGame(operaGame).game]);
    await tester.pumpAndSettle();
    expect(find.text('Paul Morphy'), findsNothing, reason: 'only players are here');
    expect(find.text('From files, and played here\n1 game, 0 analysed'), findsOneWidget);
    await tester.tapAndSettle(find.text('Other games'));
    expect(find.text('Paul Morphy'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Back to Games'));
    // The real sites do not mind upper case.
    web.pages[lichess.replaceFirst('ada', 'Ada')] = web.pages[lichess]!;
    await tester.tapAndSettle(find.text('Ada'));
    expect(find.byType(Checkbox, skipOffstage: false), findsNWidgets(3));
    expect(find.text('Paul Morphy'), findsNothing);
  });

  testWidgets('games from a file lead to the page about their player', (tester) async {
    await tester.startApp();
    addGames();
    await findPlayer(tester, 'ada');
    await tester.tapAndSettle(find.byTooltip('Back to Games'));
    FakeClipboard(tester.binding.defaultBinaryMessenger).text = [
      for (final id in ['dddddddd', 'eeeeeeee'])
        '[Site "https://lichess.org/$id"]\n[White "Ada"]\n[Black "Bob"]\n\n1. e4 *',
    ].join('\n\n');
    await tester.tapAndSettle(find.text('Import games'));
    await tester.tapAndSettle(find.text('Paste'));
    await tester.tapAndSettle(find.text('Import 2 games'));
    expect(find.text('Lichess · 2 games kept here'), findsOneWidget);
  });

  group('the page about a player', () {
    /// Ada has twelve analysed games in the library, and the site has only others.
    Future<void> openAda(WidgetTester tester, {bool isUser = false}) async {
      await tester.startApp(screen: Screens.desktop);
      addGames();
      final analysis = GameAnalysis.read(operaAnalysis);
      for (var i = 0; i < 12; i++) {
        final game = readGame(
          operaGame
              .replaceFirst('Paul Morphy', 'Bob')
              .replaceFirst('Duke Karl / Count Isouard', 'Ada')
              .replaceFirst('1858.??.??', '2025.11.${10 + i}')
              .replaceFirst('[Result', '[Site "https://lichess.org/opera${100 + i}"]\n[Result'),
        ).game;
        final [(:id, isNew: _)] = tester.library.add([game]);
        tester.library.setAnalysis(id, game, analysis);
      }
      await findPlayer(tester, 'ada');
      if (isUser) await tester.tapAndSettle(find.text('This is me'));
    }

    testWidgets('says what their games say, although they are not the user', (tester) async {
      await openAda(tester);
      expect(find.text('What the games of Ada say'), findsOneWidget);
      expect(find.text('“You” is Ada here.'), findsOneWidget);
      expect(find.textContaining('12 games · 0% of the points'), findsOneWidget);
      expect(find.text('Lichess · 12 games kept here'), findsOneWidget);
      expect(find.text('Blitz 1512 · Bullet 1498'), findsNothing);
      expect(find.text('Bullet 1498 · Blitz 1512'), findsOneWidget);
      // Nothing was said about the user, so nothing is remembered as if it was.
      expect(database.select('SELECT id FROM games WHERE facts IS NOT NULL'), isEmpty);

      await tester.tapAndSettle(find.text('This is me'));
      expect(find.text('What your games say'), findsOneWidget);
      expect(find.textContaining('“You” is'), findsNothing);
      expect(database.select('SELECT id FROM games WHERE facts IS NULL'), isEmpty);
    });

    testWidgets('leads to everything they say, to a topic, and back', (tester) async {
      await openAda(tester);
      tester.container().read(routerProvider).go('/games/players/lichess/ada/about/cause-tactic');
      await tester.pumpAndSettle();
      expect(find.text('Practise'), findsOneWidget);
      await tester.tapAndSettle(find.textContaining('Bob – Ada').first);
      expect(find.byType(ReportScreen), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back to the games'));
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(find.text('This is me'), findsOneWidget);

      await tester.tapAndSettle(find.text('See everything'));
      await tester.tapAndSettle(find.widgetWithText(Tab, 'Mistakes'));
      expect(find.text('Why your moves were mistakes'), findsOneWidget);
      await tester.tapAndSettle(find.text('You allowed a check, a capture or a double attack'));
      expect(find.text('Practise'), findsOneWidget);
      // Not to the page about the player, because the user came from here.
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(find.widgetWithText(Tab, 'Overview'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(find.text('This is me'), findsOneWidget);
    });

    testWidgets('says what is still being analysed below what is known', (tester) async {
      await openAda(tester);
      final list = find
          .descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(checkboxes().first, 200, scrollable: list);
      await tester.ensureVisible(checkboxes().first);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(checkboxes().first);
      await tester.tap(find.text('Analyse 1 game').last);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Analysing. 1 game is left.', skipOffstage: false), findsOneWidget);
      expect(find.text('See everything', skipOffstage: false), findsOneWidget);
    });

    testWidgets('has the games of the site and of the library, the latest first', (tester) async {
      await openAda(tester);
      expect(find.text('15 games'), findsOneWidget);
      final list = find
          .descendant(of: find.byType(CustomScrollView), matching: find.byType(Scrollable))
          .first;
      await tester.scrollUntilVisible(
        find.textContaining('21 November 2025'),
        200,
        scrollable: list,
      );
      final latest = tester.getTopLeft(find.byType(Checkbox).last).dy;
      expect(latest, lessThan(tester.getTopLeft(find.textContaining('21 November 2025').first).dy));
    });

    testWidgets('leads to a game, and the game back to the player', (tester) async {
      await openAda(tester);
      await tester.enterText(find.byType(TextField), 'night');
      await tester.pumpAndSettle();
      expect(find.text('12 games'), findsWidgets);
      final game = find.text('Bob').first;
      await tester.ensureVisible(game);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(game);
      expect(find.byType(ReportScreen), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back to the games'));
      // Where the user was in the list.
      expect(find.byType(ReportScreen), findsNothing);
      expect(find.text('Bob').hitTestable(), findsWidgets);
      // The players are beside it.
      expect(find.textContaining('12 games, 12 analysed'), findsOneWidget);
    });

    testWidgets('one filter is for what the games say and for the list', (tester) async {
      await openAda(tester);
      await tester.tapAndSettle(find.text('Either side'));
      await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'White'));
      expect(find.textContaining('too few games like that'), findsOneWidget);
      expect(find.text('1 game'), findsOneWidget);
    });

    testWidgets('offers to analyse until there is something to say', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      addGames();
      await findPlayer(tester, 'ada');
      expect(find.textContaining('0 of 10 games analysed'), findsOneWidget);
      await tester.tap(find.text('Analyse 3 games'));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.library.state, hasLength(3));
      expect(engine.isSearching, isTrue);
      expect(find.textContaining('Analysing. 3 games are left.'), findsOneWidget);
    });

    testWidgets('has what is in the library when the site cannot be reached', (tester) async {
      await openAda(tester);
      await tester.startApp(screen: Screens.desktop);
      web.problem = OnlineProblem.notConnected;
      await tester.openScreen('Games');
      await tester.tapAndSettle(find.text('Ada').first);
      expect(find.text('12 games'), findsOneWidget);
      expect(find.textContaining('12 games · 0% of the points'), findsOneWidget);
    });
  });

  group('the picture of a player', () {
    testWidgets('comes from Lichess, and is there without the internet later', (tester) async {
      await tester.startApp();
      addGames();
      web.pages['https://lichess.org/api/user/ada'] = '{"username": "Ada", "flair": "nature.cat"}';
      const address = 'https://lichess1.org/assets/flair/img/nature.cat.webp';
      web.pictures[address] = _picture;
      await findPlayer(tester, 'ada');
      expect('${web.asked.last}', address);
      expect(find.byType(Image), findsOneWidget);

      await tester.startApp();
      web.problem = OnlineProblem.notConnected;
      await tester.openScreen('Games');
      expect(find.byType(Image), findsOneWidget);
      expect(web.asked, isEmpty);
      await tester.tapAndSettle(find.text('Ada'));
      expect(find.byType(Image), findsOneWidget, reason: 'an error does not take it away');
    });

    testWidgets('is only fetched from where Chess.com keeps them', (tester) async {
      await tester.startApp();
      web.pages['https://api.chess.com/pub/player/ada/games/archives'] = '{"archives": []}';
      const own = 'https://images.chesscomfiles.com/uploads/ada.png';
      web.pages['https://api.chess.com/pub/player/ada'] = '{"avatar": "https://example.org/a.png"}';
      await findPlayer(tester, 'ada', site: 'Chess.com');
      expect(web.asked.map((it) => it.host).toSet(), {'api.chess.com'});
      expect(find.byType(Image), findsNothing);

      web
        ..pages['https://api.chess.com/pub/player/ada'] = '{"avatar": "$own"}'
        ..pictures[own] = _picture;
      await tester.tapAndSettle(find.text('Look for new games'));
      expect('${web.asked.last}', own);
      expect(find.byType(Image), findsOneWidget);

      // They have taken it down.
      web.pages['https://api.chess.com/pub/player/ada'] = '{}';
      await tester.tapAndSettle(find.text('Look for new games'));
      expect(find.byType(Image), findsNothing);
    });
  });

  testWidgets('a picture that is none becomes an icon', (tester) async {
    await tester.startApp();
    addGames();
    web.pages['https://lichess.org/api/user/ada'] = '{"username": "Ada", "flair": "nature.cat"}';
    web.pictures['https://lichess1.org/assets/flair/img/nature.cat.webp'] = utf8.encode('Sorry');
    await findPlayer(tester, 'ada');
    final icon = find.descendant(of: find.byType(Image), matching: find.byIcon(Icons.person));
    // Whether it is a picture turns out in real time.
    for (var i = 0; i < 100 && icon.evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
    }
    expect(icon, findsOneWidget);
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
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('Lichess has no player called nobody.'), findsOneWidget);
    for (final (problem, text) in [
      (OnlineProblem.tooManyRequests, 'Lichess asks for a break. Try again in a minute.'),
      (OnlineProblem.siteFailed, 'Lichess did not give an answer that makes sense.'),
    ]) {
      web.problem = problem;
      await tester.tapAndSettle(find.text('Look for new games'));
      expect(find.textContaining(text), findsOneWidget);
    }
    await tester.tapAndSettle(find.byTooltip('Back to Games'));
    expect(find.text('nobody'), findsNothing);
  });

  testWidgets('a wrong name can be put right', (tester) async {
    await tester.startApp();
    await findPlayer(tester, 'adda', site: 'Chess.com');
    expect(find.text('Chess.com has no player called adda.'), findsOneWidget);
    await tester.tapAndSettle(find.text('Change the name'));
    // Only the letter that is wrong has to be typed again.
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'adda');
    await tester.tapAndSettle(find.text('Cancel'));
    await tester.tapAndSettle(find.text('Change the name'));
    addGames();
    await tester.tapAndSettle(find.widgetWithText(SegmentedButton<GameSite>, 'Lichess'));
    await tester.tapAndSettle(find.text('Lichess').last);
    await tester.enterText(find.byType(TextField), 'ada');
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Add'));
    expect(find.text('Cleo'), findsOneWidget);
    expect(find.text('Ada'), findsWidgets);
  });

  testWidgets('nothing uses the internet before the user asks for it', (tester) async {
    await tester.startApp();
    for (final screen in ['Play', 'Games', 'Training', 'Settings']) {
      await tester.openScreen(screen);
    }
    expect(web.asked, isEmpty);
  });
}
