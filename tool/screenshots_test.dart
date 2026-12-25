// Renders the app at the sizes it is designed for, to look at.
//
//     flutter test tool/screenshots_test.dart
//
// The pictures go to build/screenshots. This is a test only because that is the way to render an
// app without a device. It checks nothing, so it is not in the test folder.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' show Square;
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../test/flutter_test_config.dart';
import '../test/support/app.dart';

void main() {
  setUpAll(() => testExecutable(() {}));

  for (final MapEntry(key: name, value: size) in Screens.all.entries) {
    for (final theme in ['light', 'dark']) {
      testWidgets('$name, $theme', (tester) async {
        // Tests draw shadows as black outlines unless told otherwise.
        debugDisableShadows = false;
        storePreferences({'appearance.themeMode': theme});
        await tester.startApp(screen: size);
        final prefix = '${name.replaceAll(' ', '-')}-$theme';

        await tester.tapMoves(['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5']);
        await tester.tapAt(tester.centerOf(Square.d7));
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-board');

        await tester.tap(find.text('Settings'));
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-settings');
        debugDisableShadows = true;
      });
    }
  }
}

Future<void> _save(WidgetTester tester, String name) => tester.runAsync(() async {
  final screen = tester.binding.renderViews.single;
  final image = await (screen.debugLayer! as OffsetLayer).toImage(screen.paintBounds);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  File('build/screenshots/$name.png')
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(png!.buffer.asUint8List());
});
