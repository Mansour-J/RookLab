// Runs the real app on a real device:
//
//     flutter test integration_test -d windows
//
// The other tests put stand-ins in the place of the platform. This one checks what they cannot:
// that the app starts through `main`, that the pieces and the licences are in the build, and that a
// setting reaches the disk.
import 'dart:convert';
import 'dart:io';

import 'package:chessground/chessground.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/main.dart' as rooklab;
import 'package:rooklab/storage/preferences.dart';

import '../test/support/app.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('play some moves and choose a theme', (tester) async {
    // Whoever runs this may use the app too, so their settings are put back afterwards.
    final key = PreferenceKey.themeMode.storageKey;
    final preferences = await openPreferences();
    final original = preferences.getString(key);
    addTearDown(
      () => original == null ? preferences.remove(key) : preferences.setString(key, original),
    );

    await rooklab.main();
    await tester.pumpAndSettle();
    final pieces = tester.container().read(pieceDesignProvider);
    expect(ChessgroundImages.instance.isAllLoaded(pieces.assets), isTrue);

    await tester.tapMoves(['e2e4', 'e7e5']);
    await tester.dragMove('g1f3');
    expect(tester.currentMove, 'Nf3');

    await tester.openScreen('Settings');
    for (final (label, brightness) in [('Dark', Brightness.dark), ('Light', Brightness.light)]) {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(find.text(label))).brightness, brightness);
      expect((await openPreferences()).getString(key), label.toLowerCase());
      if (Platform.isWindows || Platform.isLinux) {
        final directory = await getApplicationSupportDirectory();
        final file = File('${directory.path}/shared_preferences.json');
        expect(file.readAsStringSync(), contains('"$key":"${label.toLowerCase()}"'));
      }
    }

    await tester.openScreen('Board');
    expect(tester.currentMove, 'Nf3');
  });

  testWidgets('the build credits everybody whose work is in it', (tester) async {
    // This is the file behind the licence page.
    final file = await rootBundle.load('NOTICES.Z');
    final notices = utf8.decode(gzip.decode(file.buffer.asUint8List()));
    for (final name in [
      'rooklab',
      'chessground',
      'dartchess',
      for (final design in PieceDesign.values) '${design.name} chess pieces',
      'Atkinson Hyperlegible Next',
    ]) {
      expect(notices, contains('$name\n'));
    }
  });
}
