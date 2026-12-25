// Renders the app at the sizes it is designed for, to look at.
//
//     flutter test tool/screenshots_test.dart
//
// The pictures go to build/screenshots. This is a test only because that is the way to render an
// app without a device. It checks nothing, so it is not in the test folder.
//
// tool/site_images.py makes the pictures of the web page from them.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' show Square;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_colors.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/storage/preferences.dart';

import '../test/flutter_test_config.dart';
import '../test/support/app.dart';

/// Morphy's opera game, with notes to show what the move list can do.
const _operaGame = r'''
[Event "A night at the opera"]
[Date "1858.??.??"]
[White "Paul Morphy"]
[Black "Duke Karl / Count Isouard"]
[Result "1-0"]

1. e4 e5 2. Nf3 d6 3. d4 Bg4?! {This gives up the bishop for a knight.} (3... exd4 4. Nxd4 (4. Qxd4 Nc6 5. Bb5) 4... Nf6 $14) 4. dxe5 Bxf3 5. Qxf3 dxe5 6. Bc4 Nf6 7. Qb3 Qe7 8. Nc3 (8. Qxb7 {wins a pawn} Qb4+ {but the queens come off.}) 8... c6 9. Bg5 b5? 10. Nxb5! cxb5 11. Bxb5+ Nbd7 12. O-O-O Rd8 13. Rxd7 Rxd7 14. Rd1 Qe6 15. Bxd7+ Nxd7 16. Qb8+!! Nxb8 17. Rd8# 1-0
''';

void main() {
  setUpAll(() => testExecutable(() {}));

  for (final MapEntry(key: name, value: size) in Screens.all.entries) {
    for (final theme in ['light', 'dark']) {
      testWidgets('$name, $theme', (tester) async {
        // Tests draw shadows as black outlines unless told otherwise.
        debugDisableShadows = false;
        if (size == Screens.desktop) debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        storePreferences({'appearance.themeMode': theme});
        await tester.startApp(screen: size);
        final prefix = '${name.replaceAll(' ', '-')}-$theme';

        await _save(tester, '$prefix-new');
        await tester.tapMoves(['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5']);
        await tester.tapAt(tester.centerOf(Square.d7));
        await tester.pumpAndSettle();
        await _save(tester, '$prefix-board');

        final game = readGame(_operaGame).game.toEnd();
        await tester.show(game.goTo(game.moves[14]));
        await _save(tester, '$prefix-game');
        await tester.show(game);
        await _save(tester, '$prefix-mate');

        await tester.openScreen('Settings');
        await _save(tester, '$prefix-settings');
        debugDefaultTargetPlatformOverride = null;
        debugDisableShadows = true;
      });
    }
  }

  testWidgets('board colours and piece designs', (tester) async {
    assert(BoardColors.values.length == PieceDesign.values.length);
    for (final (index, colors) in BoardColors.values.indexed) {
      storePreferences({
        PreferenceKey.boardColors.storageKey: colors.name,
        PreferenceKey.pieceDesign.storageKey: PieceDesign.values[index].name,
      });
      await tester.startApp();
      final game = readGame(_operaGame).game.toEnd();
      await tester.show(game.goTo(game.moves[27]));
      await _save(tester, 'design-${index + 1}');
    }
  });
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
