// What is beside each other in a wide window, and what happens when that gets smaller.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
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
    Finder page(String name) => find.widgetWithText(AppBar, name);

    testWidgets('are side by side, and begin with the user', (tester) async {
      await open(tester, wide);
      expect(page('Games'), findsOneWidget);
      expect(find.text('Chess.com · You'), findsOneWidget);
      expect(find.widgetWithText(FilterChip, 'This is me'), findsOneWidget);
      expect(
        tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'This is me')).selected,
        isTrue,
      );
      expect(find.byTooltip('Back to Games'), findsNothing);
      await tester.tapAndSettle(find.text('bob').first);
      expect(
        tester.widget<FilterChip>(find.widgetWithText(FilterChip, 'This is me')).selected,
        isFalse,
      );
      expect(page('Games'), findsOneWidget);
    });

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

    // The user's own page has a name too.
    for (final isUser in [false, true]) {
      testWidgets(
        'the name comes into the bar when the page is scrolled${isUser ? ', the user\'s too' : ''}',
        (tester) async {
          await open(tester, Screens.phone);
          tester
              .container()
              .read(playersProvider.notifier)
              .setIsUser(GameSite.lichess, 'bob', isUser: isUser);
          web.pages['https://lichess.org/api/games/user/bob'] = [
            for (var i = 0; i < 12; i++)
              lichessGame(id: 'game${1000 + i}', white: 'bob', black: 'Opponent $i'),
          ].join('\n');
          await tester.openAt('/games/players/lichess/bob');
          expect(page('bob'), findsNothing);
          await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
          await tester.pumpAndSettle();
          expect(page('bob').hitTestable(), findsOneWidget);
        },
      );
    }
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

  testWidgets('“What your games say” leads back to where it was opened', (tester) async {
    await tester.startApp(onBoard: false);
    tester.addManyGames(12);
    await tester.openScreen('Training');
    await tester.ensureVisible(find.text('What your games say'));
    await tester.pumpAndSettle();
    await tester.tapAndSettle(find.text('What your games say'));
    await tester.tapAndSettle(find.byTooltip('Back'));
    expect(find.widgetWithText(AppBar, 'Training'), findsOneWidget);
  });
}
