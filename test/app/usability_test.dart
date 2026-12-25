// Checks that hold for every screen, at every size: nothing overflows, text is readable, controls
// are large enough to tap and have a label.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/storage/preferences.dart';

import '../support/app.dart';

/// Visits every screen and calls [check] there.
Future<void> _onEveryScreen(WidgetTester tester, Future<void> Function(String name) check) async {
  // With a message on the board, the case with the most text.
  await tester.tapMoves(['f2f3', 'e7e5', 'g2g4', 'd8h4']);
  await check('board');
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
        await _onEveryScreen(tester, (_) async => expect(tester.takeException(), isNull));
      });
    }

    for (final theme in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets('meets the accessibility guidelines on a $name, ${theme.name}', (tester) async {
        final semantics = tester.ensureSemantics();
        storePreferences({PreferenceKey.themeMode.storageKey: theme.name});
        await tester.startApp(screen: screen);
        await _onEveryScreen(tester, (_) async {
          await expectLater(tester, meetsGuideline(textContrastGuideline));
          await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
          await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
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
