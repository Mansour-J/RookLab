import 'dart:async';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/exercises/explanation_words.dart';
import 'package:rooklab/features/games/games_screen.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/insights/insight_rows.dart';
import 'package:rooklab/features/insights/insights_tab.dart';
import 'package:rooklab/features/insights/main_finding.dart';
import 'package:rooklab/features/insights/topic_words.dart';
import 'package:rooklab/features/insights/topic_work.dart';
import 'package:rooklab/features/openings/openings_screen.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_screen.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/insights/explanation.dart';
import 'package:rooklab/insights/game_facts.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/insights/missed_chance.dart';
import 'package:rooklab/insights/mistake_cause.dart';
import 'package:rooklab/insights/tactics.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/l10n/app_localizations_en.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/training/training.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/exercises.dart';
import '../support/games.dart';
import '../support/insights.dart';
import '../support/texts.dart';

extension on WidgetTester {
  Future<void> openInsights(
    int games, {
    Side side = Side.black,
    Size screen = Screens.phone,
  }) async {
    await startApp(screen: screen);
    addManyGames(games, side: side);
    await goTo('/games/insights');
  }

  Future<void> goTo(String location) async {
    container().read(routerProvider).go(location);
    await pumpAndSettle();
  }

  /// Ten lost games with everything that can cost points, and ten won ones with everything that can go well.
  void addTellingGames() {
    const parts = {
      GamePart.first: MoveTotals(moves: 10, loss: 200),
      GamePart.second: MoveTotals(moves: 10, loss: 1500),
    };
    const hasty = MoveTotals(moves: 20, blunders: 5);
    for (var i = 0; i < 10; i++) {
      addGameThatSays(
        number: i,
        result: '0-1',
        opening: 'Bird Opening',
        turningPoint: i < 4 ? 3 : null,
        best: i < 2 ? 0.9 : 0.6,
        end: i >= 7 ? 0.4 : 0.1,
        resigned: i >= 7,
        missedMates: i < 2 ? [1] : const [],
        hastyBlunders: i < 3 ? [3] : const [],
        parts: {...parts, if (i < 3) GamePart.third: const MoveTotals(moves: 1, blunders: 5)},
        times: {
          if (i < 3) ...{
            ThinkingTime.under2: hasty,
            ThinkingTime.longer: const MoveTotals(moves: 60),
          },
        },
      );
      addGameThatSays(
        number: 100 + i,
        opening: 'Italian Game',
        ratings: (1500, 1750),
        end: 0.9,
        chances: [(ply: 3, isTaken: i > 0, kind: ChanceKind.quiet, tactic: null)],
        parts: parts,
      );
    }
  }

  /// What is said about each thing, from top to bottom.
  List<(String, String)> get rows => [
    for (final FindingCard(:title, :text) in widgetList<FindingCard>(find.byType(FindingCard)))
      (title, text),
  ];

  Iterable<Arrow> get arrows => widget<Chessboard>(find.byType(Chessboard)).shapes.whereType();
}

/// The user loses most in moves 11 to 20.
Insights _insightsWithWeakPart() => Insights([
  for (var i = 0; i < 10; i++)
    InsightGame.of(
      (
        id: '$i',
        white: null,
        black: null,
        event: null,
        date: null,
        result: '1-0',
        moves: 40,
        side: 'white',
        isAnalysed: true,
        whiteAccuracy: null,
        blackAccuracy: null,
        link: null,
        timeControl: null,
      ),
      Side.white,
      GameFacts(
        playedAt: null,
        rating: null,
        opponentRating: null,
        opening: null,
        mistakes: const [],
        turningPoint: null,
        chances: const [],
        missedMates: const [],
        hastyBlunders: const [],
        best: (ply: 0, chances: 0.5),
        end: (ply: 40, chances: 0.5),
        resigned: false,
        parts: {
          for (final part in GamePart.values)
            part: part.to == null
                ? const MoveTotals()
                : MoveTotals(moves: 10, loss: part == GamePart.second ? 1500 : 200),
        },
        times: {for (final time in ThinkingTime.values) time: const MoveTotals()},
      ),
    )!,
]);

void main() {
  group('the page', () {
    testWidgets('explains that it needs more games, and offers to analyse some', (tester) async {
      await tester.openInsights(9);
      expect(find.textContaining('9 of 10 games analysed.'), findsOneWidget);
      // They are from files, so only a name can say which are the user's.
      expect(find.widgetWithText(FilledButton, 'Games'), findsOneWidget);
    });

    testWidgets('says what the games have in common', (tester) async {
      await tester.openInsights(12);
      expect(find.textContaining('12 games · 0% of the points'), findsOneWidget);
      expect(find.text('Why your moves were mistakes'), findsOneWidget);
      expect(find.byType(CountRow), findsWidgets);
      expect(find.text('Accuracy by month'), findsOneWidget);
      // All of it is on one page, the most important first.
      final places = [
        for (final text in [
          'No single habit stands out.',
          'Why your moves were mistakes',
          '12 games · 0% of the points · 78% accuracy',
          'Over time',
          'Pawns given away per move',
        ])
          tester.getTopLeft(find.text(text)).dy,
      ];
      expect(places, [...places]..sort());
    });

    testWidgets('shows only some of the games', (tester) async {
      await tester.openInsights(12);
      await tester.ensureVisible(find.text('Filter'));
      await tester.pumpAndSettle();
      await tester.filterBy('White');
      expect(find.textContaining('too few games like that'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Remove this filter'));
      expect(find.text('No single habit stands out.'), findsOneWidget);
    });

    testWidgets('names what costs the most, why, and what to do about it', (tester) async {
      await tester.startApp();
      tester.addTellingGames();
      await tester.goTo('/games/insights');
      // The one in the most lost games.
      expect(find.text('Work on this first'), findsOneWidget);
      expect(find.text('One opening costs you points'), findsOneWidget);
      expect(
        find.text(
          'In the Bird Opening as White you made 0% of the points, and 50% in all games together.',
        ),
        findsOneWidget,
      );
      // The button says so already.
      expect(find.textContaining('Look up its usual moves'), findsNothing);
      expect(find.widgetWithText(FilledButton, 'Open this opening'), findsOneWidget);

      await tester.tapAndSettle(find.text('See the games'));
      expect(find.textContaining('Look up its usual moves'), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'One opening costs you points'), findsOneWidget);
      expect(find.text('Ada – Opponent 9'), findsOneWidget);
      expect(find.textContaining('Ada – Opponent 10'), findsNothing);
    });

    testWidgets('has a button for each advice, which does what that says', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      tester.addTellingGames();

      // The engine has seen no mistakes in these games, so there are none to practise.
      for (final (finding, label, check) in [
        (Finding.oneMistake, 'Practise', () => find.text('No mistakes here. Well played!')),
        (Finding.missedMates, 'Practise', () => find.text('No mistakes here. Well played!')),
        (Finding.hurry, 'Practise', () => find.text('No mistakes here. Well played!')),
        (Finding.weakPart, 'Practise', () => find.text('No mistakes here. Well played!')),
        (Finding.opening, 'Open this opening', () => find.byType(OpeningsScreen)),
        (Finding.unconverted, 'Play one of them on', () => find.byType(PlayScreen)),
        (Finding.resigned, 'Play one of them on', () => find.byType(PlayScreen)),
      ]) {
        await tester.goTo('/games/insights');
        final page = tester.element(find.byType(InsightsTab));
        // On a page of its own, because only one of them is the first.
        final route = MaterialPageRoute<void>(
          builder: (_) => Consumer(
            builder: (context, ref, _) {
              final work = workOn(
                context,
                ref,
                insights: ref.watch(insightsProvider(const UserGames())),
                finding: finding,
              )!;
              return Scaffold(
                body: FilledButton(onPressed: work.start, child: Text(work.label)),
              );
            },
          ),
        );
        unawaited(Navigator.push(page, route));
        await tester.pumpAndSettle();
        final button = find.widgetWithText(FilledButton, label);
        expect(button, findsOneWidget, reason: finding.name);
        await tester.tapAndSettle(button);
        expect(check(), findsWidgets, reason: finding.name);
        if (route.isActive) Navigator.removeRoute(page, route);
        await tester.goTo('/games');
      }
    });

    testWidgets('has its advice as a card that can stand on any page', (tester) async {
      await tester.startApp();
      Future<void> pumpCard() async {
        final page = tester.element(find.byType(Scaffold).first);
        unawaited(
          Navigator.push(
            page,
            MaterialPageRoute<void>(
              builder: (_) => const Scaffold(
                body: SingleChildScrollView(
                  child: MainFinding(UserGames(), path: '/training/games/insights'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      await pumpCard();
      expect(tester.getSize(find.byType(MainFinding)).height, 0, reason: 'there is nothing to say');
      tester.addTellingGames();
      await tester.pumpAndSettle();
      expect(find.text('One opening costs you points'), findsOneWidget);
      await tester.tapAndSettle(find.text('See the games'));
      expect(
        '${tester.container().read(routerProvider).routeInformationProvider.value.uri}',
        '/training/games/insights/finding-opening',
      );
    });

    testWidgets('has no button for an opening that is not in the book', (tester) async {
      await tester.startApp();
      for (var i = 0; i < 20; i++) {
        tester.addGameThatSays(
          number: i,
          result: i < 10 ? '0-1' : '1-0',
          opening: i < 10 ? 'Nobody’s Opening' : 'Italian Game',
        );
      }
      await tester.goTo('/games/insights');
      expect(find.text('One opening costs you points'), findsOneWidget);
      expect(find.text('Open this opening'), findsNothing);
      expect(find.textContaining('Look up its usual moves'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'See the games'), findsOneWidget);
    });

    testWidgets('names everything else that stands out, with the numbers', (tester) async {
      await tester.startApp();
      tester.addTellingGames();
      await tester.goTo('/games/insights');
      expect(tester.rows, [
        // What explains the losses comes first, and of that what is in the most games.
        (
          'One move decides your games',
          '4 of your 10 losses turned on a single move. Before it the game was open, and after it you were '
              'never back in it.',
        ),
        (
          'You blunder when you hurry',
          '100% of your blunders came after less than four seconds, but only 25% of your moves did.',
        ),
        ('Won games slip away', '2 of 2 games where you were three pawns ahead or more'),
        (
          'You miss mates',
          '2 times there was a mate in five moves or less, and you played something else.',
        ),
        (
          'Moves 11 to 20 cost you the most',
          'There you give away 1.50 pawns per move on average, and 0.84 in the whole game.',
        ),
        ('You give up too early', '3 times you gave up although the position was not lost.'),
        ('You punish mistakes', '9 of 10 chances taken'),
        ('You rarely blunder', 'No blunder in 17 of 20 longer games'),
        (
          'You hold out against stronger players',
          'You did not lose 10 of 10 games against players who are 200 points or more above you.',
        ),
      ]);

      final row = find.text('You give up too early');
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.tapAndSettle(row);
      expect(find.widgetWithText(AppBar, 'You give up too early'), findsOneWidget);
      expect(find.textContaining('was not lost.\n\nPlay these positions on'), findsOneWidget);
      expect(find.textContaining('Ada – Opponent'), findsNWidgets(3));
    });

    testWidgets('says how well the user knows each idea, and leads to the games', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      List<ChanceFact> chances(int taken, int missed, ChanceKind kind, [Tactic? tactic]) => [
        for (var i = 0; i < taken + missed; i++)
          (ply: 3, isTaken: i < taken, kind: kind, tactic: tactic),
      ];
      for (var i = 0; i < 10; i++) {
        tester.addGameThatSays(
          number: i,
          chances: i > 0
              ? const []
              : [
                  ...chances(10, 0, ChanceKind.movedFree),
                  ...chances(7, 3, ChanceKind.quiet, Tactic.fork),
                  ...chances(2, 8, ChanceKind.attack, Tactic.pin),
                  ...chances(1, 0, ChanceKind.quiet, Tactic.skewer),
                ],
        );
      }
      await tester.goTo('/games/insights');
      expect(find.text('No mistakes yet. Well played!'), findsOneWidget);
      // What happened most often is first.
      expect(
        [
          for (final CountRow(:label, :count) in tester.widgetList<CountRow>(find.byType(CountRow)))
            (label, count),
        ],
        [('To attack a piece', 8), ('A quiet move, which is hard to find', 3)],
      );
      for (final (idea, level) in [
        ('Unprotected pieces', 'You know this'),
        ('Fork', 'Getting there'),
        ('Pin', 'Work on this'),
        ('Skewer', 'Too few cases'),
      ]) {
        expect(
          find
              .ancestor(of: find.text(idea), matching: find.byType(Column))
              .evaluate()
              .any(
                (column) =>
                    find
                        .descendant(
                          of: find.byElementPredicate((it) => it == column),
                          matching: find.text(level),
                        )
                        .evaluate()
                        .length ==
                    1,
              ),
          isTrue,
          reason: idea,
        );
      }
      expect(find.text('Discovered attack'), findsNothing);
      expect(tester.widget<TextButton>(find.widgetWithText(TextButton, 'Used 10')).enabled, isTrue);
      expect(
        tester.widget<TextButton>(find.widgetWithText(TextButton, 'Allowed 0').first).enabled,
        isFalse,
      );

      await tester.ensureVisible(find.text('Missed 8'));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text('Missed 8'));
      expect(find.widgetWithText(AppBar, 'Pin: Missed'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back'));
      await tester.tapAndSettle(find.text('To attack a piece'));
      expect(find.widgetWithText(AppBar, 'To attack a piece'), findsOneWidget);
    });

    testWidgets('shows how ratings, time, openings and opponents go', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      for (var i = 0; i < 31; i++) {
        final date = '2025.${10 + i ~/ 11}.${'${1 + i % 11}'.padLeft(2, '0')}';
        final isWon = i % 2 == 0;
        tester
          ..addGameThatSays(
            number: i,
            date: date,
            ratings: (1600 - i, 1900),
            result: isWon ? '1-0' : '0-1',
            opening: 'Italian Game',
            parts: const {
              GamePart.first: MoveTotals(moves: 10, loss: 200),
              GamePart.second: MoveTotals(moves: 10, loss: 1500),
            },
            times: const {
              ThinkingTime.under2: MoveTotals(moves: 1, blunders: 3),
              ThinkingTime.longer: MoveTotals(moves: 3, blunders: 1),
            },
          )
          ..addGameThatSays(
            number: 100 + i,
            date: date,
            site: GameSite.chessCom,
            timeControl: '600',
            ratings: (900 + i, 900),
            result: '1/2-1/2',
          );
      }
      // Too few to say anything about them.
      tester.addGameThatSays(number: 200, timeControl: '60', ratings: (1400, 1000));
      await tester.goTo('/games/insights');

      final rows = {
        for (final row in tester.widgetList<NumberRow>(find.byType(NumberRow)))
          row.label: [...row.values, ?row.detail].join(' · '),
      };
      expect(rows, {
        'Lichess · Blitz': '1570 · −30 in the last 30 games',
        'Chess.com · Rapid': '930 · +30 in the last 30 games',
        'Moves 1 to 10': '0.20',
        'Moves 11 to 20': '1.50',
        'Less than 2 seconds': '25% · 75%',
        '2 to 4 seconds': '0% · 0%',
        '4 to 10 seconds': '0% · 0%',
        '10 to 30 seconds': '0% · 0%',
        'Longer': '75% · 25%',
        'Italian Game, as White': '52% · 16 won, 0 drawn, 15 lost',
        'About your rating': '50% · 0 won, 31 drawn, 0 lost',
        'Rated 200 or more above you': '52% · 16 won, 0 drawn, 15 lost',
      });
      final weak = tester.widget<Text>(find.text('Moves 11 to 20')).style!.fontWeight;
      expect(weak, FontWeight.w700);
      expect(tester.widget<Text>(find.text('Moves 1 to 10')).style!.fontWeight, isNot(weak));
      // Two numbers in a row mean nothing to somebody who only hears them.
      expect(
        find.bySemanticsLabel(RegExp('25% of the moves, 75% of the blunders')),
        findsOneWidget,
      );
      expect(find.text('Points by month'), findsOneWidget);
      expect(find.textContaining('A chart appears here'), findsNothing);
    });

    testWidgets('says when there are too few months for a chart', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      for (var i = 0; i < 10; i++) {
        tester.addGameThatSays(number: i);
      }
      await tester.goTo('/games/insights');
      expect(find.textContaining('A chart appears here once'), findsOneWidget);
      expect(find.text('Points by month'), findsNothing);
      expect(find.text('Time for a move'), findsNothing);
    });

    testWidgets('can look at the last months only', (tester) async {
      await tester.startApp(
        overrides: [clockProvider.overrideWithValue(() => DateTime(2025, 12, 20))],
      );
      for (var i = 0; i < 24; i++) {
        tester.addGameThatSays(number: i, date: i < 12 ? '2025.12.01' : '2025.10.15');
      }
      await tester.goTo('/games/insights');
      expect(find.textContaining('24 games ·'), findsOneWidget);
      await tester.ensureVisible(find.text('Filter'));
      await tester.pumpAndSettle();
      await tester.filterBy('Last month');
      expect(find.textContaining('12 games ·'), findsOneWidget);
      await tester.ensureVisible(find.text('Filter (1)'));
      await tester.pumpAndSettle();
      await tester.filterBy('Last 3 months');
      expect(find.textContaining('24 games ·'), findsOneWidget);
    });

    testWidgets('analyses the games that are needed', (tester) async {
      await tester.startApp();
      final id = tester.library.add([readGame(operaGame).game]).single.id;
      tester.library.setSide(id, Side.black);
      await tester.goTo('/games/insights');
      expect(find.textContaining('0 of 10 games analysed.'), findsOneWidget);
      expect(find.text('1 game not analysed'), findsOneWidget);
      await tester.tap(find.text('Analyse'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Analysing. 1 game is left.'), findsOneWidget);
      expect(engine.isSearching, isTrue);
    });

    testWidgets('leads to the players if there is nothing to analyse', (tester) async {
      await tester.openInsights(9);
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Games'));
      expect(find.byType(GamesScreen), findsOneWidget);
    });

    testWidgets('finds nothing out twice', (tester) async {
      await tester.openInsights(12);
      expect(database.select('SELECT id FROM games WHERE facts IS NULL'), isEmpty);
      final id = tester.library.state.first.id;
      tester.library.setSide(id, Side.white);
      expect(database.select('SELECT id FROM games WHERE facts IS NULL').single['id'], id);
      await tester.pumpAndSettle();
      expect(database.select('SELECT id FROM games WHERE facts IS NULL'), isEmpty);
    });
  });

  group('a topic', () {
    testWidgets('leads to the moments, each to its game, and back', (tester) async {
      await tester.openInsights(12);
      final insights = tester.container().read(insightsProvider(const UserGames()));
      final cause = MistakeCause.values.firstWhere((cause) => insights.of(cause).isNotEmpty);
      final (:game, :ply) = insights.of(cause).first;

      await tester.goTo('/games/insights/${cause.id}');
      await tester.tapAndSettle(find.textContaining('Paul Morphy').first);
      expect(tester.container().read(reportProvider(game))!.index, ply);
      expect(find.text('What did it cost?'), findsOneWidget);

      await tester.tapAndSettle(find.byTooltip('Back to the games'));
      expect(find.text('Practise'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(find.text('Why your moves were mistakes'), findsOneWidget);
    });

    testWidgets('can be practised', (tester) async {
      await tester.openInsights(12);
      final insights = tester.container().read(insightsProvider(const UserGames()));
      final cause = MistakeCause.values.firstWhere((cause) => insights.of(cause).isNotEmpty);
      await tester.goTo('/games/insights/${cause.id}');
      await tester.tapAndSettle(find.text('Practise'));
      expect(find.text('1 of 10'), findsOneWidget);
      // It has no address of its own, but the button needs the place of the bar here too.
      expect(find.byType(NavigationBar), findsNothing);
      await tester.tapAndSettle(find.byTooltip('Stop practising'));
      expect(find.text('Practise'), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('goes on after a look at the game', (tester) async {
      for (final screen in [Screens.phone, Screens.desktop]) {
        await tester.openInsights(12, screen: screen);
        final insights = tester.container().read(insightsProvider(const UserGames()));
        final cause = MistakeCause.values.firstWhere((cause) => insights.of(cause).isNotEmpty);
        await tester.goTo('/games/insights/${cause.id}');
        await tester.tapAndSettle(find.text('Practise'));
        await tester.pressButton('Hint');
        await tester.pressButton('Show the answer');
        await tester.pressButton('Next');
        expect(find.text('2 of 10'), findsOneWidget);
        await tester.pressButton('Hint');
        await tester.pressButton('Show the answer');
        final link = find.text('Show it in the game');
        await tester.ensureVisible(link);
        await tester.pumpAndSettle();
        await tester.tapAndSettle(link);
        expect(find.byType(ReportScreen), findsOneWidget);

        await tester.tapAndSettle(find.byTooltip('Back'));
        expect(find.text('2 of 10'), findsOneWidget);
        await tester.pressButton('Next');
        expect(find.text('3 of 10'), findsOneWidget);
        await tester.tapAndSettle(find.byTooltip('Stop practising'));
        expect(find.text('Practise'), findsOneWidget);
      }
    });

    testWidgets('goes back from practising to its games', (tester) async {
      await tester.openInsights(12);
      await tester.goTo('/games/insights/cause-tactic');
      await tester.tapAndSettle(find.text('Practise'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('Practise'), findsOneWidget);
    });

    testWidgets('without a mistake that the engine saw cannot be practised', (tester) async {
      await tester.startApp();
      tester.addTellingGames();
      await tester.goTo('/games/insights/finding-opening');
      await tester.tapAndSettle(find.text('Practise'));
      expect(find.text('No mistakes here. Well played!'), findsOneWidget);
      expect(find.text('Ada – Opponent 9'), findsOneWidget);
    });

    testWidgets('about won games that were not won lets the user play on', (tester) async {
      await tester.startApp();
      tester.addTellingGames();
      await tester.goTo('/games/insights/finding-unconverted');
      expect(find.text('Practise'), findsNothing);
      // How it stood is worth more here than how good the last move was.
      expect(find.text('Equal'), findsNWidgets(2));
      await tester.tapAndSettle(find.byTooltip('Play on from here').first);
      expect(find.text('You make the first move.'), findsOneWidget);
      await tester.tapAndSettle(startGameButton);
      final state = tester.container().read(playProvider)!;
      expect(state.setup.side, Side.white);
      expect(state.game.start.position.fen, startsWith('rnbqkbnr/pppp1ppp/8/4p3/4P3/8/PPPP1PPP/'));
      tester.container().read(playProvider.notifier).close();
      await tester.pumpAndSettle();
    });

    testWidgets('that is not there says so', (tester) async {
      await tester.openInsights(12);
      await tester.goTo('/games/insights/nothing');
      expect(find.text('There are no such games any more.'), findsOneWidget);
    });

    test('has a name', () {
      final l10n = AppLocalizationsEn();
      final insights = _insightsWithWeakPart();
      final topics = <Topic>[
        ...Finding.values,
        ...Strength.values,
        ...MistakeCause.values,
        ...Blow.values,
        ...ChanceKind.values,
        for (final idea in Idea.values)
          for (final use in IdeaUse.values) IdeaTopic(idea, use),
      ];
      final names = [for (final topic in topics) topic.title(l10n, insights)];
      expect(names.toSet(), hasLength(topics.length));
      expect({for (final topic in topics) topic.id}, hasLength(topics.length));
    });

    test('is described with words of its own', () {
      final l10n = AppLocalizationsEn();
      expectOwnTexts('strength', Strength.values, (it) => it.label(l10n));
      expectOwnTexts('cause', MistakeCause.values, (it) => it.label(l10n));
      expectOwnTexts('blow', Blow.values, (it) => it.label(l10n));
      expectOwnTexts('chance', ChanceKind.values, (it) => it.label(l10n));
      expectOwnTexts('idea', IdeaUse.values, (it) => it.label(l10n));
      expectOwnTexts('level', IdeaLevel.values, (it) => it.label(l10n));
      expectOwnTexts('advise', Finding.values, (it) => it.advice(l10n));
      expectOwnTexts(
        'finding',
        Finding.values.where((it) => it != Finding.weakPart).toList(),
        (it) => it.titleIn(l10n, Insights(const [])),
      );
      final icons = {
        for (final finding in Finding.values) finding.icon,
        for (final strength in Strength.values) strength.icon,
      };
      expect(icons, hasLength(Finding.values.length + Strength.values.length));
    });

    test('says what there is to know about it', () {
      final l10n = AppLocalizationsEn();
      final insights = _insightsWithWeakPart();
      expect(Finding.weakPart.about(l10n, insights), contains('1.50 pawns per move'));
      expect(Finding.weakPart.about(l10n, insights), endsWith(l10n.adviseWeakPart));
      expect(MistakeCause.mate.about(l10n, insights), 'Why your moves were mistakes');
      expect(Blow.check.about(l10n, insights), 'Where the answer hit');
      expect(ChanceKind.mate.about(l10n, insights), 'The chances you missed');
      expect(Strength.clean.about(l10n, insights), contains('10 of 10 longer games'));
      expect(const IdeaTopic(Idea.pin, IdeaUse.missed).about(l10n, insights), isNull);
    });
  });

  group('the explanation', () {
    Future<void> open(WidgetTester tester, int ply) async {
      await tester.startApp(screen: Screens.desktop);
      final id = tester.addOperaGame();
      tester.library.setSide(id, Side.black);
      await tester.goTo('/games/$id?ply=$ply');
    }

    testWidgets('of a mistake answers questions, and an arrow shows the answer', (tester) async {
      await open(tester, 18);
      expect(find.text('Why was it wrong?'), findsOneWidget);
      expect(find.textContaining('The best answer is ♞xb5.'), findsOneWidget);
      final arrow = tester.arrows.single;
      expect((arrow.orig, arrow.dest), (Square.c3, Square.b5));
    });

    testWidgets('of a good move says what it does', (tester) async {
      await open(tester, 33);
      expect(find.text('What does this move do?'), findsOneWidget);
      expect(find.text('It is checkmate.'), findsOneWidget);
    });

    testWidgets('comes with arrows for the better move and the one that was played', (
      tester,
    ) async {
      await open(tester, 17);
      expect(
        {for (final arrow in tester.arrows) (arrow.orig, arrow.dest)},
        {(Square.e8, Square.d8), (Square.b7, Square.b5)},
      );
    });
  });

  group('the answers about a move', () {
    final l10n = AppLocalizationsEn();

    /// What is said about [played] to its player, by question. Before it the [score] was this for White.
    Map<String, String> answers(
      String fen,
      String played,
      String? answer, {
      Score score = const PawnScore(0),
      Score after = const PawnScore(0),
      String? best,
    }) {
      final game = gameFrom(fen, [played]);
      final reviewed = ReviewedMove(
        game.moves.single,
        positionBefore: game.start.position,
        before: AnalysedPosition(score, [if (best != null) move(best)]),
        after: AnalysedPosition(after, [...?answer?.split(' ').map(move)]),
      );
      final words = ExplanationWords(
        l10n,
        Explanation(reviewed),
        user: game.start.position.turn,
        nameOf: (move) => move.san,
      );
      return {for (final (:question, :answer) in words.questions) question: answer};
    }

    const afterE4 = 'rnbqkbnr/pppppppp/8/8/4P3/8/PPPP1PPP/RNBQKBNR b KQkq - 0 1';
    const afterNf3 = 'rnbqkbnr/pppp1ppp/8/4p3/4P3/5N2/PPPP1PPP/RNBQKB1R b KQkq - 1 2';
    const trap = 'r4b1r/pp1k1pp1/3p3p/3P1b2/3p4/1P1P3P/P1PB2P1/4RRK1 b - - 2 17';

    for (final (name, fen, played, answer, reason) in [
      ('a piece for nothing', afterNf3, 'd8h4', 'f3h4', 'It costs the queen on h4: nobody'),
      (
        'a bad exchange',
        'r1bqkbnr/pppp1ppp/2n5/4p3/2B1P3/5N2/PPPP1PPP/RNBQK2R b KQkq - 3 3',
        'c6d4',
        'f3d4',
        'Nxd4 takes the knight on d4. It can be recaptured, but that is not enough.',
      ),
      (
        'an exchange',
        'rn1qkbnr/ppp2ppp/3p4/4P3/4P1b1/5N2/PPP2PPP/RNBQKB1R b KQkq - 0 4',
        'g4f3',
        'd1f3',
        'Nothing is lost, but this exchange helps the other side.',
      ),
      ('a check', afterE4, 'f7f6', 'd1h5', 'It allows the check Qh5+.'),
      (
        'a double attack',
        'r3r1k1/7p/8/1N6/8/8/8/6K1 b - - 0 1',
        'h7h6',
        'b5c7',
        'It allows the double attack Nc7.',
      ),
      (
        'a piece that it shuts in itself',
        trap,
        'g7g6',
        'g2g4',
        'After g4, the bishop on f5 is attacked and has nowhere to go. This move took its last good '
            'square.',
      ),
      (
        'two pawns that cannot both be saved',
        'rn1qkbnr/ppp2ppp/8/4p3/2B1P3/5Q2/PPP2PPP/RNB1K2R b KQkq - 1 6',
        'g8f6',
        'f3b3 d8e7 b3b7',
        'After Qb3, the pawn on b7 and the pawn on f7 can be taken, and there is no good way to save '
            'both.',
      ),
      (
        'a pawn that nothing can help',
        'k7/8/p7/P1K5/7p/8/8/8 b - - 0 1',
        'a8b8',
        'c5b6 h4h3 b6a6',
        'After Kb6, the pawn on a6 can be taken, and there is no good way to save it.',
      ),
      (
        // If Black takes the pawn, White wins much more elsewhere. The rules do not see that, but the engine does.
        'only what it does, if the engine would not take anything',
        '5rkb/5p2/8/p1q1r2p/4pBB1/p1P1P3/RnP1NPP1/1RQ3K1 w - - 0 1',
        'g4d7',
        'e5d5 d7h3 d5d1',
        'Rd5 attacks the bishop on d7.',
      ),
      (
        'a mate that comes next',
        'rnbqkbnr/pppp1ppp/8/4p3/2B1P3/8/PPPP1PPP/RNBQK1NR b KQkq - 1 2',
        'b8c6',
        'd1h5',
        'Qh5 threatens mate on the next move.',
      ),
      ('nothing in particular', afterNf3, 'a7a6', 'b1c3', 'Nothing is lost at once.'),
      ('no answer', afterNf3, 'a7a6', null, 'Nothing is lost at once.'),
      (
        'a piece that nothing protects any more',
        '3r2k1/8/8/8/3N4/8/1B6/6K1 w - - 0 1',
        'b2a3',
        'd8d4',
        'This move stopped protecting it.',
      ),
      (
        'a piece that was loose already',
        'r6k/8/8/8/N7/8/8/6K1 w - - 0 1',
        'g1h2',
        'a8a4',
        'It was attacked already, and nothing protected it.',
      ),
      (
        'a line that it opened',
        '3r2k1/8/8/8/3N4/8/8/3Q2K1 w - - 0 1',
        'd4f5',
        'd8d1',
        'The piece that moved had been standing in the way.',
      ),
    ]) {
      test('name $name', () {
        final found = answers(fen, played, answer, after: const PawnScore(150));
        expect(found['Why was it wrong?'], contains(reason));
        expect(found.containsKey('What can the other side do now?'), answer != null);
      });
    }

    test('name a piece that is attacked, and say when it cannot get away', () {
      // The pawn attacks the knight, which has other squares.
      expect(
        answers('6k1/8/8/8/3n4/8/2P4P/6K1 b - - 0 1', 'g8g7', 'c2c3')['Why was it wrong?'],
        'c3 attacks the knight on d4.',
      );
      // The knight in the corner has none.
      expect(
        answers('n5k1/7p/8/P7/8/8/4B3/2R3K1 b - - 0 1', 'h7h6', 'e2f3')['Why was it wrong?'],
        'After Bf3, the knight on a8 is attacked and has nowhere to go.',
      );
    });

    test('put a mate before everything else', () {
      final allowed = answers(
        afterE4,
        'g8f6',
        'd1h5',
        score: const PawnScore(200),
        after: const MateScore(Side.white, 2),
      );
      expect(allowed['What did it cost?'], 'You were worse. Now the other side can mate in 2.');
      expect(allowed['Why was it wrong?'], 'It allows a mate in 2.');

      final missed = answers(
        '7k/2p3pp/8/8/8/8/8/RR4K1 w - - 0 1',
        'g1f2',
        'c7c6',
        score: const MateScore(Side.white, 1),
        best: 'a1a8',
        after: const PawnScore(900),
      );
      expect(
        missed['What did it cost?'],
        'There was a mate in 1, and it is gone. You are winning now.',
      );
      expect(missed['What was better?'], 'Ra8# would have started a mate in 1. It is checkmate.');
      expect(missed['Why was it wrong?'], 'It let a mate go.');
    });

    test('say what it cost, also if the side that is ahead stays the same', () {
      String cost(int before, int after) => answers(
        '3r2k1/8/8/8/8/8/P7/6K1 w - - 0 1',
        'a2a3',
        null,
        score: PawnScore(before),
        after: PawnScore(after),
      )['What did it cost?']!;
      expect(cost(0, -900), 'You were level. Now you are losing.');
      expect(cost(900, 400), 'You are still winning, but by less than before.');
      expect(cost(-400, -900), 'You were losing already, and it got worse.');
    });

    test('name the tactics in the best answer', () {
      for (final (fen, uci, words) in [
        ('2r3k1/8/8/3N4/8/8/8/6K1 w - - 0 1', 'd5e7', 'It is a fork: one piece attacks'),
        ('4k3/8/2n5/8/8/8/8/4KB2 w - - 0 1', 'f1b5', 'It is a pin: a piece cannot leave'),
        ('3q4/8/8/8/3k4/8/8/R5K1 w - - 0 1', 'a1d1', 'It is a skewer: the piece in front'),
        (
          '3qk3/6r1/8/8/3N4/8/8/3RK3 w - - 0 1',
          'd4f5',
          'It is a discovered attack on the queen on d8',
        ),
      ]) {
        final position = positionFrom(fen);
        expect(
          MoveIdeas.of(position, move(uci)).inWords(l10n).join(' '),
          contains(words),
          reason: uci,
        );
      }
    });
  });

  group('giving up', () {
    /// A game that White won without a mate, and in which the engine saw this at the end.
    Future<void> open(WidgetTester tester, String last, {Side? side}) async {
      await tester.startApp(screen: Screens.desktop);
      final game = readGame('[White "Ada"]\n[Black "Bob"]\n[Result "1-0"]\n\n1. e4 e5 2. Nf3 1-0')
          .game;
      final id = tester.library.add([game]).single.id;
      tester.library
        ..setSide(id, side)
        ..setAnalysis(
          id,
          game,
          GameAnalysis.read(
            '{"version": 1, "depth": 16, "positions": ["20 e2e4", "20 e7e5", "20 g1f3", "$last"]}',
          ),
        );
      await tester.goTo('/games/$id?ply=3');
    }

    testWidgets('too early is said, with the move that was left', (tester) async {
      await open(tester, '60 b8c6', side: Side.black);
      expect(find.text('Was it time to give up?'), findsOneWidget);
      expect(
        find.text(
          'No. The engine did not see your position as lost, but as slightly worse. It would have gone on '
          'with ♞c6.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('is also said about the other side', (tester) async {
      await open(tester, '60', side: Side.white);
      expect(
        find.text('No. The engine did not see Black’s position as lost, but as slightly worse.'),
        findsOneWidget,
      );
    });

    testWidgets('in time is said too', (tester) async {
      await open(tester, '900 b8c6', side: Side.black);
      expect(find.text('Yes. The engine thinks that the position was lost.'), findsOneWidget);
    });

    testWidgets('when ahead is no question, because it was the clock', (tester) async {
      await open(tester, '-300 b8c6', side: Side.black);
      expect(find.text('Was it time to give up?'), findsNothing);
    });
  });

  testWidgets('where nothing was wrong, it leads to the next mistake', (tester) async {
    await tester.startApp(screen: Screens.desktop);
    final id = tester.addOperaGame();
    await tester.goTo('/games/$id?ply=0');
    expect(find.textContaining('Go to a move that was not good'), findsOneWidget);
    await tester.tapAndSettle(find.widgetWithText(OutlinedButton, 'Next mistake'));
    expect(tester.container().read(reportProvider(id))!.index, 12);
    expect(find.text('Why was it wrong?'), findsOneWidget);
  });

  group('playing on', () {
    testWidgets('starts from before the mistake, and survives a restart', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      final id = tester.addOperaGame();
      tester.library.setSide(id, Side.black);
      await tester.goTo('/games/$id?ply=18');
      final button = find.text('Play on from before this move');
      await tester.ensureVisible(button);
      await tester.tapAndSettle(button);
      expect(find.text('You make the first move.'), findsOneWidget);

      await tester.tapAndSettle(startGameButton);
      final state = tester.container().read(playProvider)!;
      final start = state.game.start.position;
      expect((start.turn, state.setup.side), (Side.black, Side.black));
      expect(readPlay(writePlay(state))!.game.start.position.fen, start.fen);
      tester.container().read(playProvider.notifier).close();
      await tester.pumpAndSettle();
    });

    testWidgets('can be called off', (tester) async {
      await tester.startApp(screen: Screens.desktop);
      final id = tester.addOperaGame();
      await tester.goTo('/games/$id?ply=18');
      final button = find.text('Play on from before this move');
      await tester.ensureVisible(button);
      await tester.tapAndSettle(button);
      await tester.tapAndSettle(find.byTooltip('Cancel'));
      expect(find.text('You make the first move.'), findsNothing);
    });
  });
}
