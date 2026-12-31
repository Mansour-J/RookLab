// What is beside each other in a wide window, and what happens when that gets smaller.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';

import '../support/app.dart';
import '../support/games.dart';
import '../support/web.dart';

void main() {
  const wide = Size(1100, 800);

  group('the players and their games', () {
    Future<void> open(WidgetTester tester, Size screen) async {
      await tester.startApp(onBoard: false, screen: screen);
      tester.container().read(playersProvider.notifier)
        ..see(GameSite.lichess, 'bob')
        ..see(GameSite.chessCom, 'ada')
        ..setIsUser(GameSite.chessCom, 'ada', isUser: true);
      await tester.openScreen('Games');
    }

    /// The name at the top of a page about a player.
    Finder page(String name) => find.widgetWithText(NavigationToolbar, name);

    /// What it says about them there.
    final isUser = find.textContaining('You · ');

    testWidgets('are side by side, and begin with the user', (tester) async {
      await open(tester, wide);
      expect(page('Games'), findsOneWidget);
      expect(find.text('Chess.com · You'), findsOneWidget);
      expect(page('ada'), findsOneWidget);
      expect(isUser, findsOneWidget);
      expect(find.byTooltip('Back to Games'), findsNothing);
      await tester.tapAndSettle(find.text('bob').first);
      expect(page('bob'), findsOneWidget);
      expect(isUser, findsNothing);
      expect(page('Games'), findsOneWidget);
    });

    // The app and the privacy page promise it.
    testWidgets('ask no site for anything before the user does', (tester) async {
      await open(tester, wide);
      web.pages['https://lichess.org/api/games/user/bob'] = lichessGame(
        id: 'game1000',
        white: 'bob',
        black: 'Eve',
      );
      expect(find.text('Chess.com · You'), findsOneWidget);
      expect(web.asked, isEmpty);

      // Choosing somebody is asking for their games.
      await tester.tapAndSettle(find.text('bob').first);
      expect(web.asked, isNotEmpty);
      expect(web.asked.where((it) => '$it'.contains('ada')), isEmpty);
      expect(gamesOf('Eve'), findsOneWidget);

      // They stay, and nobody is asked again, when the page is there by itself.
      tester
          .container()
          .read(playersProvider.notifier)
          .setIsUser(GameSite.chessCom, 'ada', isUser: false);
      web.asked.clear();
      await tester.openScreen('Today');
      await tester.openScreen('Games');
      expect(web.asked, isEmpty);
    });

    for (final button in ['Get the games', 'New games']) {
      testWidgets('have a button to ask: “$button”', (tester) async {
        await tester.startApp(onBoard: false, screen: wide);
        web.pages['https://lichess.org/api/games/user/bob'] = lichessGame(
          id: 'game1000',
          white: 'bob',
        );
        tester.container().read(playersProvider.notifier).see(GameSite.lichess, 'bob');
        await tester.openScreen('Games');
        expect(web.asked, isEmpty);
        await tester.tapAndSettle(find.text(button));
        expect(web.asked.where((it) => '$it'.contains('/games/user/bob')), hasLength(1));
        expect(find.text('Get the games'), findsNothing);
        expect(gamesOf('bob'), findsOneWidget);
      });
    }

    testWidgets('keep the player that is open when the window gets smaller', (tester) async {
      await open(tester, wide);
      await tester.tapAndSettle(find.text('bob').first);
      tester.resizeTo(Screens.phone);
      await tester.pumpAndSettle();
      expect(page('Games'), findsNothing);
      expect(find.text('bob'), findsWidgets);
      expect(find.text('ada'), findsNothing);
      await tester.tapAndSettle(find.byTooltip('Back to Games'));
      expect(find.text('ada'), findsOneWidget);
      expect(find.text('bob'), findsOneWidget);
    });

    testWidgets('are one after the other on a phone, and with large text', (tester) async {
      await open(tester, Screens.phone);
      expect(find.byType(AppBar), findsOneWidget);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester, wide);
      expect(find.byType(AppBar), findsOneWidget);
    });

    testWidgets('the name stays in the bar, whatever is below it', (tester) async {
      await open(tester, Screens.phone);
      web.pages['https://lichess.org/api/games/user/bob'] = [
        for (var i = 0; i < 12; i++)
          lichessGame(id: 'game${1000 + i}', white: 'bob', black: 'Opponent $i'),
      ].join('\n');
      await tester.openAt('/games/players/lichess/bob');
      expect(page('bob'), findsOneWidget);
      await tester.drag(find.byKey(const PageStorageKey('games')), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: page('bob'), matching: find.text('bob')).hitTestable(),
        findsOneWidget,
      );
    });

    testWidgets('keep the place in a tab that is opened from beside the players', (tester) async {
      await tester.startApp(onBoard: false, screen: wide);
      web.pages['https://lichess.org/api/games/user/bob'] = '';
      tester.container().read(playersProvider.notifier).see(GameSite.lichess, 'bob');
      tester.library.add([
        for (var i = 10; i < 30; i++)
          readGame(
            '[Site "https://lichess.org/aaaaaa$i"]\n[Date "2025.11.$i"]\n[White "bob"]\n'
            '[Black "Eve"]\n\n1. e4 *',
          ).game,
      ]);
      await tester.openScreen('Games');
      await tester.enterText(find.byType(TextField), 'eve');
      await tester.pumpAndSettle();
      await tester.drag(find.byKey(const PageStorageKey('games')), const Offset(0, -400));
      await tester.pumpAndSettle();
      final day = tester.getTopLeft(find.text('24 November 2025'));

      // The page at the address of the player takes over from the one that was there by itself.
      await tester.tapAndSettle(find.widgetWithText(Tab, 'Insights'));
      await tester.tapAndSettle(find.widgetWithText(Tab, 'Games'));
      expect(tester.getTopLeft(find.text('24 November 2025')), day);
      await tester.drag(find.byKey(const PageStorageKey('games')), const Offset(0, 1000));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'eve');
    });
  });

  testWidgets('before a game the choices are in two columns, with “Play” below', (tester) async {
    double x(String text) => tester.getTopLeft(find.text(text).first).dx;
    await tester.startApp(onBoard: false, screen: const Size(1366, 768));
    await tester.openAt('/play');
    expect(x('Your side'), greaterThan(x('Opponent') + 300));
    // Nothing is out of sight on a laptop.
    for (final text in ['Without help', 'Comment on my moves']) {
      expect(find.text(text).hitTestable(), findsOneWidget, reason: text);
    }
    await tester.startApp(onBoard: false);
    await tester.openAt('/play');
    expect(x('Your side'), x('Opponent'));
  });

  testWidgets('the shelf has as many columns as there is room for', (tester) async {
    await tester.startApp(onBoard: false, screen: Screens.desktop);
    final shelf = tester.container().read(bookShelfProvider.notifier);
    for (var i = 1; i <= 4; i++) {
      await shelf.add((name: 'Book $i.pgn', bytes: utf8.encode('[White "$i"]\n\n1. e4 *')));
    }
    await tester.openScreen('Books');
    int columns() =>
        {for (var i = 1; i <= 4; i++) tester.getTopLeft(find.text('Book $i')).dx}.length;
    expect(columns(), 3);
    tester.resizeTo(Screens.phone);
    await tester.pumpAndSettle();
    expect(columns(), 1);
  });

  testWidgets('what is about the own games leads back to their page, and that to the first', (
    tester,
  ) async {
    await tester.startApp(onBoard: false);
    tester.addManyGames(12);
    await tester.openScreen('Today');
    await tester.ensureVisible(find.text('Learn from your own games'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('Learn from your own games'));
    for (final entry in ['What they say', 'Puzzles', 'Your openings']) {
      await tester.ensureVisible(find.text(entry));
      await tester.pumpAndSettle();
      await tester.tapAndSettle(find.text(entry));
      expect(find.widgetWithText(AppBar, 'Learn from your own games'), findsNothing);
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(find.widgetWithText(AppBar, 'Learn from your own games'), findsOneWidget);
    }
    await tester.tapAndSettle(find.byTooltip('Back to Today'));
    expect(find.widgetWithText(AppBar, 'Today'), findsOneWidget);
  });
}
