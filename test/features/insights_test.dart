import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/insights/insight_rows.dart';
import 'package:rooklab/features/insights/topic_words.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/insights/missed_chance.dart';
import 'package:rooklab/insights/mistake_cause.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/l10n/app_localizations_en.dart';
import 'package:rooklab/library/game_group.dart';

import '../support/app.dart';
import '../support/games.dart';

extension on WidgetTester {
  Future<void> openInsights(int games, {Side side = Side.black}) async {
    await startApp();
    addManyGames(games, side: side);
    await goTo('/games/insights');
  }

  Future<void> goTo(String location) async {
    container().read(routerProvider).go(location);
    await pumpAndSettle();
  }

  Iterable<Arrow> get arrows => widget<Chessboard>(find.byType(Chessboard)).shapes.whereType();
}

void main() {
  group('the page', () {
    testWidgets('explains that it needs more games, and offers to analyse some', (tester) async {
      await tester.openInsights(9);
      expect(find.textContaining('Only 9 of your games are analysed so far.'), findsOneWidget);
      expect(find.text('Games from Lichess or Chess.com'), findsOneWidget);
    });

    testWidgets('says what the games have in common', (tester) async {
      await tester.openInsights(12);
      expect(find.textContaining('12 games · 0% of the points'), findsOneWidget);
      await tester.tapAndSettle(find.widgetWithText(Tab, 'Mistakes'));
      expect(find.text('Why your moves were mistakes'), findsOneWidget);
      expect(find.byType(CountRow), findsWidgets);
      await tester.tapAndSettle(find.widgetWithText(Tab, 'Progress'));
      expect(find.text('Accuracy by month'), findsOneWidget);
    });

    testWidgets('shows only some of the games', (tester) async {
      await tester.openInsights(12);
      await tester.tapAndSettle(find.text('Either side'));
      await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'White'));
      expect(find.textContaining('too few games like that'), findsOneWidget);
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
      expect(find.widgetWithText(Tab, 'Overview'), findsOneWidget);
    });

    testWidgets('can be practised', (tester) async {
      await tester.openInsights(12);
      final insights = tester.container().read(insightsProvider(const UserGames()));
      final cause = MistakeCause.values.firstWhere((cause) => insights.of(cause).isNotEmpty);
      await tester.goTo('/games/insights/${cause.id}');
      await tester.tapAndSettle(find.text('Practise'));
      expect(find.text('Mistake 1 of 10'), findsOneWidget);
      await tester.tapAndSettle(find.byTooltip('Stop practising'));
      expect(find.text('Practise'), findsOneWidget);
    });

    testWidgets('that is not there says so', (tester) async {
      await tester.openInsights(12);
      await tester.goTo('/games/insights/nothing');
      expect(find.text('There are no such games any more.'), findsOneWidget);
    });

    test('has a name', () {
      final l10n = AppLocalizationsEn();
      final insights = Insights(const []);
      final topics = <Topic>[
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

      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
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
