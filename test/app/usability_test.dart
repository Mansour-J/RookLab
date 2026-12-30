// Checks that every screen fits, at every size. test/app/accessibility_test.dart checks the rest.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/engine_options.dart';
import '../support/every_screen.dart';
import '../support/updates.dart';

/// Signs that everybody knows. Everything else has its name on it or beside it, because nobody holds a button down to
/// find out what it is. This list may only get shorter.
final _known = [
  // Going back, closing, searching, and what else there is.
  RegExp('^Back( to .*)?\$'),
  RegExp('^(Close|Cancel|Search.*|Clear.*)\$'),
  RegExp('^More(: .*)?\$'),
];

/// The names of all buttons that are only a sign.
Iterable<String> _signs(WidgetTester tester) => [
  for (final button in find.byType(IconButton).hitTestable().evaluate())
    if (find
        .descendant(of: find.byElementPredicate((it) => it == button), matching: find.byType(Text))
        .evaluate()
        .isEmpty)
      (button.widget as IconButton).tooltip ??
          button.findAncestorWidgetOfExactType<Tooltip>()?.message ??
          '?',
].map((name) => name.replaceFirst(RegExp(r' \([^)]*\)\$'), ''));

void main() {
  final signs = <String>{};

  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    for (final textSize in [1.0, 1.3, 2.0]) {
      testWidgets(
        'everything fits on a $name with text at ${textSize}x',
        variant: platformOf(screen),
        (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = textSize;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.startApp(screen: screen);
          // Text that overflows is reported as an exception.
          Future<void> check(String name) async {
            expect(tester.takeException(), isNull, reason: name);
            for (final sign in _signs(tester)) {
              if (!signs.add(sign) || _known.any((it) => it.hasMatch(sign))) continue;
              debugPrint('SIGN $sign @ $name');
            }
          }

          await onEveryScreen(tester, check);
          final installer = FakeInstaller();
          final site = FakeSite();
          await tester.startApp(
            screen: screen,
            updateInstaller: installer,
            overrides: site.overrides,
          );
          await onEveryUpdate(tester, installer, site, check);
          await onUpdatePrompt(tester, screen, check);
          await onEngineOptions(tester, screen, check);
          await onStatistics(tester, screen, check);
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
