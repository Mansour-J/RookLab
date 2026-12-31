import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/games/game_card.dart';
import 'package:rooklab/features/games/player_entries.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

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

  /// The rows of the games.
  Finder rows() => find.byType(GameCard);

  Finder name(String player) => find.textContaining(player, findRichText: true);

  final list = find.byKey(const PageStorageKey('games'));

  /// The button of the line about games that are not analysed.
  final analyse = find.widgetWithText(FilledButton, 'Analyse').hitTestable();

  testWidgets('a game is imported and analysed when it is opened', (tester) async {
    await tester.startApp();
    addGames();
    await findPlayer(tester, 'ada');
    expect(name('Cleo'), findsOneWidget);
    expect(find.text('Won'), findsOneWidget);
    expect(find.text('Lost'), findsOneWidget);
    expect(find.text('Drawn', skipOffstage: false), findsOneWidget);

    await tester.tap(name('Cleo'));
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
    await tester.filterBy('Blitz');
    expect(name('Cleo'), findsNothing);
    expect(rows(), findsNWidgets(2));
    expect(find.byIcon(Icons.check_box_outline_blank), findsNothing, reason: 'nobody chooses yet');
    await tester.chooseGames();
    expect(find.text('Tap a game to choose it'), findsOneWidget);
    expect(find.byIcon(Icons.check_box_outline_blank), findsNWidgets(2));
    await tester.tapAndSettle(find.text('Choose all 2'));
    expect(find.text('2 chosen'), findsOneWidget);
    await tester.tap(analyse);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('2 games are being analysed'), findsOneWidget);
    expect(find.text('Analysing. 2 games are left.'), findsOneWidget);
    expect(tester.library.state, hasLength(2));
    expect(find.byIcon(Icons.check_box), findsNothing);
    expect(rows(), findsNWidgets(2), reason: 'none is there twice');
  });

  testWidgets('the games of one result can be shown, and a choice can be dropped', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    addGames();
    await findPlayer(tester, 'ada');
    await tester.filterBy('Lost');
    expect(rows(), findsOneWidget);
    expect(name('Cleo'), findsOneWidget);
    // A long press begins to choose too.
    await tester.longPress(rows());
    await tester.pumpAndSettle();
    expect(find.text('1 chosen'), findsOneWidget);
    await tester.tapAndSettle(rows());
    expect(find.text('Tap a game to choose it'), findsOneWidget);
    await tester.tapAndSettle(rows());
    expect(find.byIcon(Icons.check_box), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Choose none'));
    expect(find.byIcon(Icons.check_box), findsNothing);
    expect(find.byIcon(Icons.check_box_outline_blank), findsNothing);
    expect(find.byTooltip('Choose none'), findsNothing);
    expect(tester.library.state, isEmpty);
  });

  testWidgets('several games are deleted at once, and come back', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    addGames();
    await findPlayer(tester, 'ada');
    await tester.chooseGames();
    final delete = find.widgetWithText(TextButton, 'Delete');
    await tester.tapAndSettle(find.text('Choose all 3'));
    // They are on the site only.
    expect(tester.widget<TextButton>(delete).enabled, isFalse);
    await tester.tapAndSettle(find.byTooltip('Choose none'));
    for (final id in ['dddddddd', 'eeeeeeee', 'ffffffff']) {
      tester.library.add([
        readGame('[Site "https://lichess.org/$id"]\n[White "Ada"]\n[Black "$id"]\n\n1. e4 *').game,
      ]);
    }
    await tester.pumpAndSettle();
    await tester.chooseGames();
    await tester.tapAndSettle(name('dddddddd'));
    await tester.tapAndSettle(name('eeeeeeee'));
    await tester.tapAndSettle(delete);
    expect(find.textContaining('2 games'), findsOneWidget);
    expect(tester.library.state.single.black, 'ffffffff');
    await tester.tapAndSettle(find.text('Undo'));
    expect(tester.library.state, hasLength(3));
  });

  testWidgets('a game that cannot be read says so, and does not stop the others', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    final broken = jsonDecode(lichessGame(id: 'dddddddd', black: 'Eve')) as Map<String, dynamic>;
    web.pages[lichess] = [
      jsonEncode({...broken, 'pgn': '[FEN "nonsense"]\n\n1. e4 *'}),
      lichessGame(id: 'aaaaaaaa'),
    ].join('\n');
    await findPlayer(tester, 'ada');
    await tester.tapAndSettle(name('Eve'));
    expect(find.text('This game cannot be read.'), findsOneWidget);
    expect(find.byType(ReportScreen), findsNothing);

    // The message goes after a while.
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(analyse);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Analysing. 1 game is left.'), findsOneWidget);
    expect(tester.library.state.single.black, 'Bob');
  });

  testWidgets('all chosen games are added, also when the page is left', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    web.pages[lichess] = [
      for (var i = 0; i < 45; i++) lichessGame(id: 'game${1000 + i}', black: 'Player $i'),
    ].join('\n');
    await findPlayer(tester, 'ada');
    await tester.chooseGames();
    await tester.tapAndSettle(find.text('Choose all 45'));
    await tester.tap(analyse);
    await tester.tap(find.text('Today'));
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
    await tester.tapAndSettle(name('Eve'));
    expect(find.text('This game cannot be read.'), findsOneWidget);
    await tester.longPress(name('Bob'));
    await tester.pumpAndSettle();
    expect(find.text('1 chosen'), findsOneWidget);
    expect(find.text('This game cannot be read.'), findsNothing);
  });

  testWidgets('says whose games they are, also in the library', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    addGames();
    await findPlayer(tester, 'ada');
    // Added before anything is known about the user.
    await tester.longPress(name('Bob'));
    await tester.pumpAndSettle();
    await tester.tap(analyse);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.library.state.single.userSide, isNull);

    await tester.tap(find.byTooltip('More').hitTestable());
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('This is me'));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.library.state.single.userSide, Side.white);
    await tester.longPress(name('Cleo'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(analyse);
    await tester.pump(const Duration(seconds: 1));
    expect(tester.library.state.map((it) => it.userSide), containsAll([Side.white, Side.black]));
  });

  testWidgets('players are remembered as they write themselves, until removed', (tester) async {
    await tester.startApp();
    addGames();
    await findPlayer(tester, 'ada');
    await tester.pressThisIsMe();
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
    expect(name('Paul Morphy'), findsNothing, reason: 'only players are here');
    expect(find.text('From files, and played here\n1 game, 0 analysed'), findsOneWidget);
    await tester.tapAndSettle(find.text('Other games'));
    expect(name('Paul Morphy'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Back to Games'));
    // The real sites do not mind upper case.
    web.pages[lichess.replaceFirst('ada', 'Ada')] = web.pages[lichess]!;
    await tester.tapAndSettle(find.text('Ada'));
    expect(rows(), findsNWidgets(3));
    expect(name('Paul Morphy'), findsNothing);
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
    // Two of the site, which are the same as before, and the two of the file.
    expect(rows(), findsNWidgets(5));
    expect(find.widgetWithText(Tab, 'Games'), findsOneWidget);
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
    }

    /// What is above the tabs.
    Finder header(String text) =>
        find.descendant(of: find.byType(AppBar), matching: find.text(text)).hitTestable();

    Future<void> openTab(WidgetTester tester, String label) =>
        tester.tapAndSettle(find.widgetWithText(Tab, label));

    String location(WidgetTester tester) =>
        '${tester.container().read(routerProvider).routeInformationProvider.value.uri}';

    const ada = '/games/players/lichess/ada';

    testWidgets('has four tabs, each with an address, and going back leaves them', (tester) async {
      await tester.startApp();
      addGames();
      await findPlayer(tester, 'ada');
      expect(location(tester), ada);
      for (final (label, path, shown) in [
        ('Insights', '$ada/insights', find.textContaining('0 of 10 games analysed')),
        ('Openings', '$ada/plays', find.text('What Ada played here')),
        ('Ratings', '$ada/ratings', find.textContaining('From the games that are loaded')),
        ('Games', ada, name('Cleo')),
      ]) {
        await openTab(tester, label);
        expect(location(tester), path);
        expect(shown.hitTestable(), findsWidgets, reason: label);
        // The address alone leads there too.
        await tester.openAt('/games');
        await tester.openAt(path);
        expect(shown.hitTestable(), findsWidgets, reason: path);
      }
      await openTab(tester, 'Insights');
      await openTab(tester, 'Ratings');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(location(tester), '/games');
    });

    testWidgets('changes its tab with a swipe, but not from the board', (tester) async {
      await tester.startApp();
      addGames();
      await findPlayer(tester, 'ada');
      Future<void> swipe() async {
        await tester.flingFrom(const Offset(350, 700), const Offset(-300, 0), 1500);
        await tester.pumpAndSettle();
      }

      await swipe();
      expect(location(tester), '$ada/insights');
      await swipe();
      expect(location(tester), '$ada/plays');
      await swipe();
      expect(location(tester), '$ada/plays');
    });

    testWidgets('keeps what was searched, filtered and scrolled in another tab', (tester) async {
      await openAda(tester);
      await tester.enterText(find.byType(TextField), 'bob');
      await tester.pumpAndSettle();
      await tester.filterBy('Lost');
      expect(name('Cleo'), findsNothing);
      await tester.drag(list, const Offset(0, -300));
      await tester.pumpAndSettle();
      final day = tester.getTopLeft(find.text('17 November 2025'));

      await openTab(tester, 'Insights');
      // The filter is the same here, and can be seen.
      expect(find.widgetWithText(InputChip, 'Lost').hitTestable(), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Filter (1)').hitTestable(),
        200,
        scrollable: find.byType(Scrollable).hitTestable().last,
      );
      await openTab(tester, 'Games');
      expect(tester.getTopLeft(find.text('17 November 2025')), day);
      await tester.drag(list, const Offset(0, 2000));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'bob');

      await openTab(tester, 'Insights');
      await tester.drag(find.byType(Scrollable).hitTestable().last, const Offset(0, 2000));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.byTooltip('Remove this filter').hitTestable());
      await openTab(tester, 'Games');
      expect(find.text('Filter'), findsWidgets);
      expect(find.byType(InputChip), findsNothing);
    });

    testWidgets('says who it is, and how strong', (tester) async {
      await openAda(tester);
      expect(header('Ada'), findsOneWidget);
      // The speed that they play most comes first.
      expect(header('Lichess · Blitz 1512 · Bullet 1498'), findsOneWidget);
      await tester.pressThisIsMe();
      expect(header('You · Lichess · Blitz 1512 · Bullet 1498'), findsOneWidget);
    });

    testWidgets('says what their games say, although they are not the user', (tester) async {
      await openAda(tester);
      await openTab(tester, 'Insights');
      expect(find.text('“You” is Ada here.'), findsOneWidget);
      expect(find.textContaining('12 games · 0% of the points'), findsOneWidget);
      // Nothing was said about the user, so nothing is remembered as if it was.
      expect(database.select('SELECT id FROM games WHERE facts IS NOT NULL'), isEmpty);

      await tester.pressThisIsMe();
      expect(find.textContaining('“You” is'), findsNothing);
      expect(find.textContaining('12 games · 0% of the points'), findsOneWidget);
      expect(database.select('SELECT id FROM games WHERE facts IS NULL'), isEmpty);
    });

    testWidgets('leads to a topic, a game of it, and back', (tester) async {
      await openAda(tester);
      await openTab(tester, 'Insights');
      expect(find.text('Why your moves were mistakes'), findsOneWidget);
      await tester.tapAndSettle(find.text('Allowed a check, capture or double attack'));
      expect(location(tester), '$ada/insights/cause-tactic');
      expect(find.text('Practise'), findsOneWidget);
      await tester.tapAndSettle(find.textContaining('Bob – Ada').first);
      expect(find.byType(ReportScreen), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back to the games'));
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(location(tester), '$ada/insights');
      expect(find.text('Why your moves were mistakes'), findsOneWidget);
    });

    testWidgets('is still found at the addresses that it had', (tester) async {
      await openAda(tester);
      await tester.openAt('$ada/about/cause-tactic');
      expect(location(tester), '$ada/insights/cause-tactic');
      expect(find.text('Practise'), findsOneWidget);
      final id = tester.library.state.first.id;
      await tester.openAt('$ada/about/cause-tactic/$id');
      expect(location(tester), '$ada/insights/cause-tactic/$id');
      expect(find.byType(ReportScreen), findsOneWidget);
    });

    testWidgets('says how far the analysis is', (tester) async {
      await openAda(tester);
      expect(find.text('3 games not analysed'), findsOneWidget);
      await tester.tap(analyse);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.library.state, hasLength(15));
      expect(find.text('Analysing. 3 games are left.'), findsOneWidget);
      expect(find.textContaining('Waiting for the engine', findRichText: true), findsWidgets);
      await tester.analyseEverything();
      expect(find.textContaining('not analysed'), findsNothing);
      expect(find.textContaining('Not analysed', findRichText: true), findsNothing);
    });

    testWidgets('has the games of the site and of the library, by day', (tester) async {
      await openAda(tester);
      double y(Finder it) => tester.getTopLeft(it.first).dy;
      // Those of the site are from one day, and say what differs.
      expect(find.text('Bullet · Not analysed'), findsOneWidget);
      expect(find.text('Blitz · Not analysed'), findsNWidgets(2));
      final latest = find.text('21 November 2025');
      expect(latest, findsOneWidget);
      expect(y(rows()), lessThan(y(latest)));
      expect(y(latest), lessThan(y(find.text('20 November 2025'))));
      expect(find.textContaining('78% · 2 mistakes'), findsWidgets);
    });

    testWidgets('leads to a game, and the game back to the player', (tester) async {
      await openAda(tester);
      await tester.enterText(find.byType(TextField), 'dan');
      await tester.pumpAndSettle();
      expect(rows(), findsOneWidget);
      expect(find.text('1 game not analysed'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'bob');
      await tester.pumpAndSettle();
      final game = find.text('17 November 2025');
      await tester.scrollUntilVisible(
        game,
        200,
        scrollable: find.descendant(of: list, matching: find.byType(Scrollable)).first,
      );
      await tester.pumpAndSettle();
      final place = tester.getTopLeft(game);
      await tester.tapAndSettle(rows().hitTestable().first);
      expect(find.byType(ReportScreen), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back to the games'));
      // Where the user was in the list.
      expect(find.byType(ReportScreen), findsNothing);
      expect(tester.getTopLeft(game), place);
      // The players are beside it.
      expect(find.textContaining('12 games, 12 analysed'), findsOneWidget);
    });

    testWidgets('one filter is for what the games say and for the list', (tester) async {
      await openAda(tester);
      await tester.filterBy('White');
      expect(rows(), findsOneWidget);
      expect(find.text('Filter (1)'), findsOneWidget);
      await openTab(tester, 'Insights');
      expect(find.textContaining('too few games like that'), findsOneWidget);
      expect(find.widgetWithText(InputChip, 'White').hitTestable(), findsOneWidget);

      // All of it is dropped at once.
      await openTab(tester, 'Games');
      await tester.filterBy('Blitz');
      expect(find.text('Filter (2)'), findsOneWidget);
      await tester.tapAndSettle(find.text('Filter (2)'));
      await tester.tapAndSettle(find.text('Show all'));
      await tester.tapAndSettle(find.text('Close'));
      expect(find.text('Filter'), findsOneWidget);
      expect(find.byType(InputChip), findsNothing);
    });

    testWidgets('offers to analyse until there is something to say', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      addGames();
      await findPlayer(tester, 'ada');
      await openTab(tester, 'Insights');
      expect(find.textContaining('0 of 10 games analysed'), findsOneWidget);
      await tester.tap(analyse);
      await tester.pump(const Duration(seconds: 1));
      expect(tester.library.state, hasLength(3));
      expect(engine.isSearching, isTrue);
      expect(find.textContaining('Analysing. 3 games are left.').hitTestable(), findsOneWidget);
    });

    testWidgets('analyses the latest games first if there are many', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      web.pages[lichess] = [
        for (var i = 0; i < 25; i++)
          lichessGame(
            id: 'game${1000 + i}',
            black: 'Player $i',
            createdAt: 1766700000000 - i * 86400000,
          ),
      ].join('\n');
      await findPlayer(tester, 'ada');
      expect(find.text('25 games not analysed'), findsOneWidget);
      await tester.tap(find.text('Analyse the latest 20'));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.library.state, hasLength(20));
      expect(tester.library.state.map((it) => it.black), isNot(contains('Player 20')));
      expect(tester.library.state.map((it) => it.black), contains('Player 0'));
    });

    testWidgets('has what is in the library when the site cannot be reached', (tester) async {
      await openAda(tester);
      await tester.startApp(screen: Screens.desktop);
      web.problem = OnlineProblem.notConnected;
      await tester.openScreen('Games');
      await tester.tapAndSettle(find.text('Ada').first);
      // It is above the games, and not below all of them.
      final problem = find.textContaining('Lichess cannot be reached');
      expect(problem, findsOneWidget);
      expect(tester.getTopLeft(problem).dy, lessThan(tester.getTopLeft(rows().first).dy));
      await openTab(tester, 'Insights');
      expect(find.textContaining('12 games · 0% of the points'), findsOneWidget);

      // Whoever looks for new games from another tab is told there.
      await tester.pump(const Duration(seconds: 5));
      web.problem = OnlineProblem.tooManyRequests;
      await tester.tapAndSettle(find.text('New games'));
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining('Lichess asks for a break'),
        ),
        findsOneWidget,
      );
      web.problem = null;
      addGames();
      // The real sites do not mind upper case.
      web.pages[lichess.replaceFirst('ada', 'Ada')] = web.pages[lichess]!;
      await openTab(tester, 'Games');
      await tester.tapAndSettle(find.text('Try again'));
      expect(problem, findsNothing);
      expect(name('Cleo'), findsOneWidget);
    });

    testWidgets('has the filter beside the games on a phone held sideways', (tester) async {
      await tester.startApp(screen: Screens.phoneSideways);
      addGames();
      await tester.openAt(ada);
      final field = tester.getRect(find.byType(TextField));
      expect(tester.getTopLeft(rows().first).dx, greaterThan(field.right));
      expect(tester.getTopLeft(rows().first).dy, lessThan(field.bottom));
      expect(analyse, findsOneWidget);
      // Turned, everything is below each other.
      tester.resizeTo(Screens.phone);
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(rows().first).dy,
        greaterThan(tester.getRect(find.byType(TextField)).bottom),
      );
    });

    testWidgets('has new games in the menu if there is no room for the button', (tester) async {
      await tester.startApp(screen: Screens.smallPhone);
      await tester.openAt(ada);
      expect(find.text('New games'), findsOneWidget);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpAndSettle();
      expect(find.text('New games'), findsNothing);
      addGames();
      await tester.tapAndSettle(find.byTooltip('More'));
      await tester.tapAndSettle(find.text('Look for new games'));
      expect(name('Bob'), findsOneWidget);
    });

    testWidgets('can be the one with the games of nobody', (tester) async {
      await tester.startApp();
      await tester.openAt('/games/other');
      expect(find.widgetWithText(Tab, 'Openings'), findsOneWidget);
      // Only the sites know ratings.
      expect(find.widgetWithText(Tab, 'Ratings'), findsNothing);
      expect(find.text('New games'), findsNothing);
      tester.addOperaGame();
      await tester.pumpAndSettle();
      expect(find.textContaining('1858'), findsOneWidget);
      await tester.openAt('/games/other/ratings');
      expect(rows().hitTestable(), findsOneWidget, reason: 'the first tab is as good');
    });
  });

  group('the picture of a player', () {
    testWidgets('comes from Lichess, and is there without the internet later', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      addGames();
      web.pages['https://lichess.org/api/user/ada'] = '{"username": "Ada", "flair": "nature.cat"}';
      const address = 'https://lichess1.org/assets/flair/img/nature.cat.webp';
      web.pictures[address] = _picture;
      await findPlayer(tester, 'ada');
      expect('${web.asked.last}', address);
      expect(find.byType(Image), findsOneWidget);

      await tester.startApp(screen: Screens.desktop);
      web.problem = OnlineProblem.notConnected;
      await tester.openScreen('Games');
      expect(find.byType(Image), findsOneWidget);
      expect(web.asked, isEmpty);
      await tester.tapAndSettle(find.text('Ada').first);
      expect(find.byType(Image), findsOneWidget, reason: 'an error does not take it away');
    });

    testWidgets('is only fetched from where Chess.com keeps them', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      web.pages['https://api.chess.com/pub/player/ada/games/archives'] = '{"archives": []}';
      const own = 'https://images.chesscomfiles.com/uploads/ada.png';
      web.pages['https://api.chess.com/pub/player/ada'] = '{"avatar": "https://example.org/a.png"}';
      await findPlayer(tester, 'ada', site: 'Chess.com');
      expect(web.asked.map((it) => it.host).toSet(), {'api.chess.com'});
      expect(find.byType(Image), findsNothing);

      web
        ..pages['https://api.chess.com/pub/player/ada'] = '{"avatar": "$own"}'
        ..pictures[own] = _picture;
      await tester.tapAndSettle(find.text('New games'));
      expect('${web.asked.last}', own);
      expect(find.byType(Image), findsOneWidget);

      // They have taken it down.
      web.pages['https://api.chess.com/pub/player/ada'] = '{}';
      await tester.tapAndSettle(find.text('New games'));
      expect(find.byType(Image), findsNothing);
    });
  });

  testWidgets('a picture that is none becomes an icon', (tester) async {
    await tester.startApp(screen: Screens.desktop);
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
    expect(name('Newer'), findsOneWidget);
    expect(name('Older'), findsNothing);

    web.problem = OnlineProblem.notConnected;
    await tester.tapAndSettle(find.text('Load older games'));
    expect(find.textContaining('Chess.com cannot be reached'), findsOneWidget);
    expect(name('Newer'), findsOneWidget);
    web.problem = null;
    await tester.tapAndSettle(find.text('Try again'));
    expect(name('Older'), findsOneWidget);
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
      await tester.tapAndSettle(find.text('New games'));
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
    expect(name('Cleo'), findsOneWidget);
    expect(find.text('Ada'), findsWidgets);
  });

  testWidgets('the user has all of their accounts on one page', (tester) async {
    await tester.startApp(
      screen: Screens.desktop,
      // A day after the games, wherever this runs.
      overrides: [
        clockProvider.overrideWithValue(() => DateTime.fromMillisecondsSinceEpoch(1766786400000)),
      ],
    );
    addGames();
    const archive = 'https://api.chess.com/pub/player/adele/games/2025/12';
    web.pages.addAll({
      'https://api.chess.com/pub/player/adele/games/archives': '{"archives": ["$archive"]}',
      archive: jsonEncode({
        'games': [chessComGame(id: 1, white: 'adele', black: 'Zoe')],
      }),
    });
    final container = tester.container();
    container.read(playersProvider.notifier)
      ..see(GameSite.lichess, 'ada')
      ..setIsUser(GameSite.lichess, 'ada', isUser: true)
      ..see(GameSite.chessCom, 'adele')
      ..setIsUser(GameSite.chessCom, 'adele', isUser: true);
    // The page that leads here asks the sites. This address alone is no reason to.
    await tester.openAt('/training/games/insights');
    expect(web.asked, isEmpty);
    expect(find.text('Your games'), findsOneWidget);
    await tester.tapAndSettle(find.text('Get the games'));
    expect(web.asked.map((it) => it.host), containsAll(['lichess.org', 'api.chess.com']));
    await tester.tapAndSettle(find.widgetWithText(Tab, 'Games'));
    expect(find.text('Yesterday'), findsOneWidget);
    expect(rows(), findsNWidgets(4));
    expect(name('Zoe'), findsOneWidget);

    // What another page can say about them.
    const user = UserGames();
    expect(container.read(playerEntriesProvider(user)).first.online, isNotNull);
    expect(
      [
        for (final (:account, :speed, :rating) in container.read(currentRatingsProvider(user)))
          (account.name, speed, rating),
      ],
      [
        ('Ada', GameSpeed.blitz, 1512),
        ('adele', GameSpeed.rapid, 900),
        ('Ada', GameSpeed.bullet, 1498),
      ],
    );
    web.asked.clear();
    container.read(lookForGamesProvider)(user);
    // While that takes, asking again changes nothing.
    container.read(lookForGamesProvider)(user);
    await tester.pumpAndSettle();
    expect(web.asked.where((it) => it.path == '/api/games/user/ada'), hasLength(1));
    expect(web.asked.where((it) => it.host == 'api.chess.com'), isNotEmpty);
  });

  testWidgets('nothing uses the internet before the user asks for it', (tester) async {
    await tester.startApp();
    for (final screen in ['Play', 'Games', 'Today', 'Settings']) {
      await tester.openScreen(screen);
    }
    expect(web.asked, isEmpty);
  });
}
