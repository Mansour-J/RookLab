import 'dart:convert';

import 'package:dartchess/dartchess.dart' show NormalMove, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/design/line_chart.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/openings/book_moves.dart';
import 'package:rooklab/features/openings/played_tab.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/opening_loader.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/training.dart';

import '../support/app.dart';
import '../support/games.dart';
import '../support/web.dart';

const _ada = GamesOfPlayer(GameSite.lichess, 'Ada');

String _pgn(
  int number,
  String moves, {
  String white = 'Ada',
  String black = 'Bob',
  String date = '2025.12.20',
}) =>
    '[Site "https://lichess.org/0000000$number"]\n[Date "$date"]\n[White "$white"]\n'
    '[Black "$black"]\n[TimeControl "180"]\n\n$moves';

void main() {
  void addGames(WidgetTester tester) {
    tester.library.add([
      for (final pgn in [
        _pgn(1, '1. e4 e5 2. Nf3 1-0'),
        _pgn(2, '1. e4 c5 0-1', date: '2020.01.01'),
        _pgn(3, '1. d4 d5 1/2-1/2'),
        _pgn(4, '1. e4 e6 0-1', white: 'Cleo', black: 'Ada'),
      ])
        readGame(pgn).game,
    ]);
    tester.container().read(playersProvider.notifier).see(GameSite.lichess, 'Ada');
  }

  Finder inOwnTable(String text) =>
      find.descendant(of: find.byType(BookMoves).first, matching: find.textContaining(text));

  String location(WidgetTester tester) =>
      tester.container().read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  testWidgets('shows what a player plays as White, and as Black', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    addGames(tester);
    await tester.openAt('/games/players/lichess/Ada');
    await tester.tapAndSettle(find.widgetWithText(Tab, 'Openings'));
    expect(find.text('Starting position'), findsOneWidget);
    expect(find.text('What Ada played here'), findsOneWidget);
    expect(find.text('1 won, 1 drawn, 1 lost. So few games say little'), findsOneWidget);
    expect(inOwnTable('67%'), findsOneWidget);
    expect(inOwnTable('33%'), findsOneWidget);
    expect(find.text('What others play here'), findsOneWidget);

    tester.container().read(playedBoardProvider(_ada).notifier).play(NormalMove.fromUci('e2e4'));
    await tester.pumpAndSettle();
    expect(find.text('What was played against Ada here'), findsOneWidget);
    expect(find.text('Show the 2 games'), findsOneWidget);

    await tester.tapAndSettle(find.text('As Black'));
    expect(tester.orientation, Side.black);
    expect(find.text('What Ada played here'), findsOneWidget);
    expect(find.text('1 won, 0 drawn, 0 lost. So few games say little'), findsOneWidget);
    expect(inOwnTable('100%'), findsWidgets);

    // What is on the board stays while another tab is open.
    await tester.tapAndSettle(find.widgetWithText(Tab, 'Games'));
    expect(location(tester), '/games/players/lichess/Ada');
    await tester.tapAndSettle(find.widgetWithText(Tab, 'Openings'));
    expect(tester.orientation, Side.black);
  });

  testWidgets('the filter counts, also for the list of the games', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    addGames(tester);
    await tester.openAt('/games/players/lichess/Ada/plays');
    await tester.filterBy('Rapid');
    expect(find.text('This position is in none of these games.'), findsOneWidget);
    // The side is chosen elsewhere on the page, and the results are what it is about.
    await tester.tapAndSettle(find.text('Filter (1)'));
    expect(find.text('Speed'), findsOneWidget);
    expect(find.text('Side'), findsNothing);
    expect(find.text('Result'), findsNothing);
    await tester.tapAndSettle(find.text('Close'));
    await tester.filterBy('Blitz');
    await tester.tapAndSettle(find.text('Show the 3 games'));
    expect(find.text('Games with this position'), findsOneWidget);
    expect(find.text('3 games'), findsOneWidget);
    await tester.tapAndSettle(find.byTooltip('Close'));
    expect(find.text('Games with this position'), findsNothing);
  });

  testWidgets('a move can be played and the line learned', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    addGames(tester);
    await tester.openAt('/games/players/lichess/Ada/plays');
    await tester.tapAndSettle(inOwnTable('e4'));
    await tester.scrollUntilVisible(
      find.text('Learn it as'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'White'));
    expect(
      tester.container().read(trainingProvider).reviews(TrainingKind.opening).single.item,
      'white e4',
    );
  });

  testWidgets('loads more games for this page, and keeps one when it is opened', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    web.pages['https://lichess.org/api/games/user/Ada'] = [
      lichessGame(id: 'aaaaaaaa'),
      lichessGame(id: 'bbbbbbbb', moves: '1. d4 d5'),
    ].join('\n');
    await tester.openAt('/games/players/lichess/Ada/plays');
    final scrollable = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.text('Load up to 500 more'), 200, scrollable: scrollable);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Load up to 500 more'));
    expect(find.textContaining('2 are loaded. There are no older ones.'), findsOneWidget);
    expect(find.text('Look for new games'), findsOneWidget);
    expect(tester.library.state, isEmpty);

    await tester.drag(scrollable, const Offset(0, 5000));
    await tester.pumpAndSettle();
    expect(find.text('Show the 2 games'), findsOneWidget);
    await tester.tapAndSettle(inOwnTable('e4'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Show the game'));
    await tester.tap(gamesOf('Bob'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ReportScreen), findsOneWidget);
    expect(tester.library.state.single.link, 'https://lichess.org/aaaaaaaa');
    expect(tester.library.state.single.side, isNull);
    expect(engine.isSearching, isTrue);
  });

  testWidgets('a game of the user is known as theirs when it is opened', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    web.pages['https://lichess.org/api/games/user/Ada'] = lichessGame(id: 'aaaaaaaa');
    final container = tester.container();
    container.read(playersProvider.notifier)
      ..see(GameSite.lichess, 'Ada')
      ..setIsUser(GameSite.lichess, 'Ada', isUser: true);
    await container.read(openingLoaderProvider(_ada).notifier).load();
    await tester.openAt('/games/insights/plays');
    expect(find.text('What you played here'), findsOneWidget);
    await tester.tapAndSettle(find.text('Show the game'));
    await tester.tap(gamesOf('Bob'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(tester.library.state.single.side, 'white');
  });

  testWidgets('loading can be stopped, and says what went wrong', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    addGames(tester);
    web.problem = OnlineProblem.notConnected;
    await tester.openAt('/games/players/lichess/Ada/plays');
    final scrollable = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(find.text('Load up to 500 more'), 200, scrollable: scrollable);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load up to 500 more'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(find.textContaining('Lichess'), findsWidgets);
    expect(tester.container().read(openingLoaderProvider(_ada)).problem, web.problem);
    expect(find.text('Load up to 500 more'), findsOneWidget);
  });

  for (final (name, menu) in [('board', 'Find in my games'), ('report', 'Find in my games')]) {
    testWidgets('finds the position of the $name, and opens the report there', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      addGames(tester);
      final id = tester.library.state.first.id;
      if (name == 'board') {
        await tester.show(readGame('1. e4 e5').game.toEnd());
      } else {
        await tester.openAt('/games/$id?ply=2');
      }
      await tester.chooseFromMenu(menu);
      expect(find.text('Games with this position'), findsOneWidget);
      expect(find.textContaining('after 1 move'), findsOneWidget);
      await tester.tapAndSettle(find.descendant(of: find.byType(Dialog), matching: gamesOf('Bob')));
      expect(find.byType(Dialog), findsNothing);
      expect(location(tester), '/games/players/lichess/Ada/game/$id');
      expect(tester.currentMove ?? '', isNot(contains('Nf3')));
    });
  }

  testWidgets('finds the position of the explorer', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    addGames(tester);
    await tester.openAt('/training/openings');
    await tester.chooseFromMenu('Find in my games');
    expect(find.text('4 games'), findsOneWidget);
  });

  testWidgets('shows all ratings that Lichess knows', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    addGames(tester);
    web.pages['https://lichess.org/api/user/ada/rating-history'] = jsonEncode([
      {
        'name': 'Blitz',
        'points': [
          [2024, 0, 31, 1500],
          [2025, 11, 1, 1580],
        ],
      },
      {'name': 'Rapid', 'points': <Object>[]},
      {
        'name': 'Chess960',
        'points': [
          [2024, 0, 31, 1300],
        ],
      },
    ]);
    await tester.openAt('/games/players/lichess/Ada');
    await tester.tapAndSettle(find.widgetWithText(Tab, 'Ratings'));
    expect(find.text('31 January 2024'), findsOneWidget);
    expect(find.textContaining('1 December'), findsOneWidget);
    expect(find.text('Highest: 1580'), findsOneWidget);
    expect(find.byType(LineChart), findsOneWidget);
    expect(location(tester), '/games/players/lichess/Ada/ratings');
  });

  testWidgets('takes the ratings from the games if a site does not tell', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    tester.library.add([
      for (final (number, rating) in [(1, 900), (2, 950)])
        readGame(
          '[Link "https://www.chess.com/game/$number"]\n[Date "2025.12.0$number"]\n'
          '[White "Ada"]\n[Black "Bob"]\n[WhiteElo "$rating"]\n[TimeControl "600"]\n\n1. e4 *',
        ).game,
    ]);
    await tester.openAt('/games/players/chessCom/Ada/ratings');
    expect(find.textContaining('From the games that are loaded'), findsOneWidget);
    expect(find.text('Highest: 950'), findsOneWidget);
    expect(web.asked.where((it) => it.path.contains('stats')), isEmpty);

    // Games that are only on the site count too.
    const archive = 'https://api.chess.com/pub/player/ada/games/2025/12';
    web.pages['https://api.chess.com/pub/player/ada/games/archives'] = '{"archives": ["$archive"]}';
    web.pages[archive] = jsonEncode({
      'games': [chessComGame(id: 3)],
    });
    await tester.tapAndSettle(find.text('New games'));
    expect(find.text('Highest: 950'), findsOneWidget);
    expect(find.text('900'), findsOneWidget);

    // An answer that makes no sense counts as none.
    web.pages['https://lichess.org/api/user/bob/rating-history'] =
        '[{"name": "Blitz", "points": [1]}]';
    await tester.openAt('/games/players/lichess/Bob/ratings');
    expect(find.text('Lichess did not answer.'), findsOneWidget);
    expect(find.text('None of the games that are loaded has a rating.'), findsOneWidget);
    web.pages['https://lichess.org/api/user/cleo/rating-history'] = '{}';
    await tester.openAt('/games/players/lichess/Cleo/ratings');
    expect(find.text('Lichess did not answer.'), findsOneWidget);
    web.pages['https://lichess.org/api/user/dan/rating-history'] = '<html>';
    await tester.openAt('/games/players/lichess/Dan/ratings');
    expect(find.text('Lichess did not answer.'), findsOneWidget);
  });

  testWidgets('two accounts become one person, and two again', (tester) async {
    await tester.startApp(screen: Screens.desktop, onBoard: false);
    addGames(tester);
    tester.library.add([
      readGame('[Link "https://www.chess.com/game/1"]\n[White "adele"]\n[Black "Zoe"]\n\n1. c4 1-0')
          .game,
    ]);
    final container = tester.container();
    container.read(playersProvider.notifier).see(GameSite.chessCom, 'adele');
    await tester.openAt('/games/players/lichess/Ada');
    await tester.tapAndSettle(find.byTooltip('More').hitTestable());
    await tester.tapAndSettle(find.text('Add another account'));
    await tester.tapAndSettle(find.widgetWithText(ListTile, 'adele'));
    expect(location(tester), startsWith('/games/people/'));
    // Games of both accounts. That of Zoe has no date, so it is the last one.
    expect(gamesOf('Cleo'), findsOneWidget);
    final zoe = gamesOf('Zoe');
    final list = find.byType(Scrollable).last;
    await tester.scrollUntilVisible(zoe, 100, scrollable: list);
    expect(find.text('Day not known'), findsOneWidget);
    await tester.tapAndSettle(find.widgetWithText(Tab, 'Openings'));
    expect(find.text('Show the 4 games'), findsOneWidget);

    await tester.openAt('/games');
    expect(find.textContaining('Chess.com · Lichess\n5 games'), findsOneWidget);
    expect(find.byTooltip('Forget Ada'), findsNothing);
    await tester.tapAndSettle(find.textContaining(' / ').first);
    await tester.scrollUntilVisible(zoe, 100, scrollable: find.byType(Scrollable).last);
    await tester.pumpAndSettle();
    await tester.tapAndSettle(zoe);
    expect(find.byType(ReportScreen), findsOneWidget);

    // Each account still has its page, which leads back.
    await tester.openAt('/games/players/lichess/Ada');
    expect(zoe, findsNothing);
    await tester.tapAndSettle(find.byTooltip('More').hitTestable());
    await tester.tapAndSettle(find.text('Show all accounts together'));
    await tester.tapAndSettle(find.byTooltip('More').hitTestable());
    await tester.tapAndSettle(find.text('Separate the accounts'));
    expect(location(tester), '/games');
    // In the list, and one of them also beside it.
    expect(find.text('adele'), findsWidgets);
    expect(find.text('Ada'), findsWidgets);
    expect(find.textContaining(' / '), findsNothing);
    expect(container.read(peopleProvider), isEmpty);
  });
}
