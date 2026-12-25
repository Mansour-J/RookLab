// Checks that hold for every screen, at every size: nothing overflows, text is readable, controls
// are large enough to tap and have a label.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/storage/preferences.dart';

import '../support/app.dart';
import '../support/chess.dart';

/// A game with everything that the move list can show.
const _annotatedPgn = r'''
[Event "Candidates' Tournament, Bled, Zagreb and Belgrade"]
[Date "1959.??.??"]
[White "A player with quite a long name"]
[Black "Another player"]
[Result "1/2-1/2"]

{A comment before the first move.} 1. e4 $18 (1. d4!? $16 {is another good move, of which much could
be said} d5 (1... Nf6 2. c4 (2. Nf3) 2... e6) 2. c4) 1... e5 {Solid} 2. Nf3 Nc6 1/2-1/2
''';

final _annotatedGame = readGame(_annotatedPgn).game;

/// Visits every screen and calls [check] there.
Future<void> _onEveryScreen(WidgetTester tester, Future<void> Function(String name) check) async {
  await check('new game');

  await tester.tapAndSettle(find.byTooltip('More'));
  await check('menu');
  await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'Load a game or position'));
  await tester.enterText(
    find.byType(TextField),
    '$_annotatedPgn\n\n$_annotatedPgn (2... -- 3. d4)',
  );
  // The keyboard of the phone comes up.
  tester.view.viewInsets = const FakeViewPadding(bottom: 500);
  await tester.pumpAndSettle();
  await check('load');
  tester.view.resetViewInsets();
  await tester.pumpAndSettle();
  await tester.tapAndSettle(find.text('Cancel'));

  // The status with the most text.
  await tester.show(gameFrom('7k/8/6K1/8/8/8/8/5Q2 w - - 0 1', ['f1f7']));
  await check('game over');
  final main = _annotatedGame.goTo(_annotatedGame.start.children.first);
  for (final (name, game) in [
    ('annotated game', _annotatedGame),
    ('annotated game, in the main line', main),
    ('annotated game, in a variation', main.nextVariation()),
    ('annotated game, at the end', _annotatedGame.toEnd()),
  ]) {
    await tester.show(game);
    await check(name);
  }
  await tester.tap(find.text('Settings').last);
  await tester.pumpAndSettle();
  await check('settings');
}

void main() {
  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    for (final textSize in [1.0, 1.3, 2.0]) {
      testWidgets('everything fits on a $name with text at ${textSize}x', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = textSize;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await tester.startApp(screen: screen);
        // Text that overflows is reported as an exception.
        await _onEveryScreen(
          tester,
          (name) async => expect(tester.takeException(), isNull, reason: name),
        );
      });
    }

    for (final theme in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('meets the accessibility guidelines on a $name, ${theme.name}', (tester) async {
        final semantics = tester.ensureSemantics();
        storePreferences({PreferenceKey.themeMode.storageKey: theme.name});
        await tester.startApp(screen: screen);
        await _onEveryScreen(tester, (name) async {
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: name);
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: name);
          // Flutter measures this in a small picture of the screen, in which the lines of a short move
          // are too thin to show their colour. The test of the theme looks at the colours themselves.
          if (const {'new game', 'settings'}.contains(name)) {
            await expectLater(tester, meetsGuideline(textContrastGuideline), reason: name);
          }
        });
        semantics.dispose();
      });
    }
  }

  for (final screen in const [Size(200, 200), Size(320, 240), Size(280, 653), Size(3840, 1200)]) {
    testWidgets('works in a window of ${screen.width} by ${screen.height}', (tester) async {
      await tester.startApp(screen: screen);
      expect(tester.takeException(), isNull);
    });
  }
}
