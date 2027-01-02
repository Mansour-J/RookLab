// Renders the pages that scan pictures, and the sheets with exercises, to look at.
//
//     flutter test tool/scan_screenshots_test.dart
//
// The pictures go to build/screenshots. As in screenshots_test.dart, this checks nothing.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/preferences.dart';

import '../test/flutter_test_config.dart';
import '../test/support/app.dart';
import '../test/support/every_screen.dart';
import '../test/support/scan_screens.dart';

void main() {
  setUpAll(() => testExecutable(() {}));
  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    for (final (look, theme, textSize) in [
      ('light', 'light', 1.0),
      ('dark', 'dark', 1.0),
      ('large', 'light', 2.0),
    ]) {
      testWidgets('$name, $look', (tester) async {
        debugDisableShadows = false;
        if (screen == Screens.desktop) debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        tester.platformDispatcher.textScaleFactorTestValue = textSize;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        var count = 0;
        Future<void> save(String page) async {
          // The pieces are loaded in real time.
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
          await tester.pump();
          final number = '${++count}'.padLeft(2, '0');
          final view = tester.binding.renderViews.single;
          await tester.runAsync(() async {
            final image = await (view.debugLayer! as OffsetLayer).toImage(view.paintBounds);
            final png = await image.toByteData(format: ui.ImageByteFormat.png);
            image.dispose();
            File('build/screenshots/scan-$name-$look-$number $page.png'.replaceAll(' ', '-'))
              ..parent.createSync(recursive: true)
              ..writeAsBytesSync(png!.buffer.asUint8List());
          });
        }

        storePreferences({PreferenceKey.themeMode.storageKey: theme});
        await onScan(tester, screen, save);
        await onSheet(tester, save);
        debugDisableShadows = true;
        debugDefaultTargetPlatformOverride = null;
      });
    }
  }
}
