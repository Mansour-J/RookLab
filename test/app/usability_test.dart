// Checks that every screen fits, at every size. test/app/accessibility_test.dart checks the rest.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/app.dart';
import '../support/document_screens.dart';
import '../support/engine_options.dart';
import '../support/every_screen.dart';
import '../support/scan_screens.dart';
import '../support/updates.dart';

/// Signs that everybody knows. Everything else has its name on it or beside it, because nobody holds a button down to
/// find out what it is.
final _known = RegExp(
  '^(${[
    // Going back, closing, searching, and what else there is.
    'Back( to .*)?', 'Close',
    'Cancel', 'Search.*', 'Clear.*', 'More(: .*)?', 'Stop (drawing|practising|training|thinking)',
    'Undo', 'Redo',
    // The arrows, for moves, mistakes, games and pages.
    '(Previous|Next) .*', 'To the (start|end)',
    'Flip board', 'Play( .*)?', 'Pause',
    // The star.
    'Mark this game', 'Remove the mark',
    // + and − next to a number.
    'One .* (more|less)',
  ].join('|')})\$',
);

/// What still has no name. This may only get shorter.
const _nameless = {
  'Look further ahead',
  'Choose none',
  'Surprise me',
  'Border around the board',
  'Swap the names',
  'Remove the drawings',
  // Four dots in their colours.
  'Green', 'Red', 'Blue', 'Yellow',
  // Beside the name of what they are for.
  'Download Lichess 100K', 'Download Lichess 1M', 'Download Lichess 6M',
  'Remove c5', 'Remove e5',
};

/// The names of all buttons that are only a sign.
Iterable<String> _signs(WidgetTester tester) sync* {
  for (final button in find.byType(IconButton).hitTestable().evaluate()) {
    final name =
        (button.widget as IconButton).tooltip ??
        button.findAncestorWidgetOfExactType<Tooltip>()?.message ??
        'A button without a name';
    // On a computer, the key comes after it.
    yield name.replaceFirst(RegExp(r' \([^)]*\)$'), '');
  }
}

void main() {
  /// All that were seen so far.
  final signs = <String>{};
  var visits = 0;

  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    for (final textSize in [1.0, 1.3, 2.0]) {
      testWidgets(
        'everything fits on a $name with text at ${textSize}x',
        variant: platformOf(screen),
        (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = textSize;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final unknown = <String>{};
          await tester.startApp(screen: screen);
          // Text that overflows is reported as an exception.
          Future<void> check(String name) async {
            expect(tester.takeException(), isNull, reason: name);
            for (final sign in _signs(tester)) {
              if (_known.hasMatch(sign)) continue;
              signs.add(sign);
              if (!_nameless.contains(sign)) unknown.add('$sign, on the page “$name”');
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
          await onDocuments(tester, screen, check);
          await onScan(tester, screen, check);
          expect(unknown, isEmpty, reason: 'These buttons need a name.');
          visits++;
        },
      );
    }
  }

  test('the list of signs without a name has none that is gone', () {
    // This can only tell after the tests above.
    if (visits < Screens.all.length * 3) return markTestSkipped('Not every page was visited.');
    expect(_nameless.difference(signs), isEmpty);
  });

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
