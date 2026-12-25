// Checks that hold for every screen, at every size: nothing overflows, text is readable, controls
// are large enough to tap and have a label.
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/storage/preferences.dart';

import '../support/app.dart';
import '../support/chess.dart';
import '../support/contrast.dart';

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

/// What runs on a device with a screen like this. On a desktop there is more to see.
TargetPlatformVariant _platformOf(Size screen) => TargetPlatformVariant.only(
  screen == Screens.desktop ? TargetPlatform.windows : TargetPlatform.android,
);

/// Visits every screen and calls [check] there.
Future<void> _onEveryScreen(WidgetTester tester, Future<void> Function(String name) check) async {
  final isDesktop = defaultTargetPlatform == TargetPlatform.windows;
  // The keyboard of a phone or tablet takes some of the room.
  Future<void> showKeyboard() async {
    if (isDesktop) return;
    tester.view.viewInsets = const FakeViewPadding(bottom: 500);
    await tester.pumpAndSettle();
  }

  Future<void> hideKeyboard() async {
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
  }

  await check('new game');

  await tester.tapAndSettle(find.byTooltip('More'));
  await check('menu');
  await tester.tapAndSettle(find.widgetWithText(MenuItemButton, 'Load a game or position'));
  await tester.enterText(
    find.byType(TextField).last,
    '$_annotatedPgn\n\n$_annotatedPgn (2... -- 3. d4)',
  );
  await showKeyboard();
  await check('load');
  await hideKeyboard();
  await tester.tapAndSettle(find.text('Cancel'));

  if (isDesktop) {
    await tester.chooseFromMenu('Keyboard shortcuts');
    await check('keyboard shortcuts');
    await tester.tapAndSettle(find.text('Close'));
  } else {
    await tester.chooseFromMenu('Type a move');
  }
  await showKeyboard();
  await check('type a move');
  await tester.typeMove('a very long text that is not a move');
  await check('type something else');
  await hideKeyboard();
  if (!isDesktop) await tester.tapAndSettle(find.byTooltip('Close'));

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

  final hasLabel = find.text('Engine').evaluate().isNotEmpty;
  await tester.tapAndSettle(hasLabel ? find.text('Engine') : find.byIcon(Icons.memory));
  await tester.show(gameFrom('r3k2r/8/8/8/8/8/8/R3K2R w KQkq - 0 1'));
  await check('engine, thinking');
  const line = 'pv a1a8 e8d7 a8h8 d7e6 h1h6 e6d5 h8d8 d5c4 d8d1 c4c3 h6h3 c3c2';
  engine.report(31, ['mate 12 $line', 'cp 1520 $line', 'cp -60 $line']);
  await tester.pumpAndSettle();
  await check('engine, with lines');
  engine.die();
  await tester.pumpAndSettle();
  await check('engine, broken');

  await tester.openScreen('Settings');
  await check('settings');
  await tester.drag(find.byType(Scrollable).last, const Offset(0, -700));
  await tester.pumpAndSettle();
  await check('settings, further down');
}

void main() {
  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    for (final textSize in [1.0, 1.3, 2.0]) {
      testWidgets(
        'everything fits on a $name with text at ${textSize}x',
        variant: _platformOf(screen),
        (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = textSize;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.startApp(screen: screen);
          // Text that overflows is reported as an exception.
          await _onEveryScreen(
            tester,
            (name) async => expect(tester.takeException(), isNull, reason: name),
          );
        },
      );
    }

    for (final theme in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'meets the accessibility guidelines on a $name, ${theme.name}',
        variant: _platformOf(screen),
        (tester) async {
          final semantics = tester.ensureSemantics();
          storePreferences({PreferenceKey.themeMode.storageKey: theme.name});
          await tester.startApp(screen: screen);
          await _onEveryScreen(tester, (name) async {
            if (screen != Screens.desktop) {
              await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: name);
            }
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: name);
            await expectEnoughContrast(tester, reason: name);
          });
          semantics.dispose();
        },
      );
    }
  }

  for (final screen in const [Size(200, 200), Size(320, 240), Size(280, 653), Size(3840, 1200)]) {
    testWidgets(
      'works in a window of ${screen.width} by ${screen.height}',
      variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.windows}),
      (tester) async {
        await tester.startApp(screen: screen);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
