// Renders the pages of the studies, to look at.
//
//     flutter test tool/studies_screenshots_test.dart
//
// The pictures go to build/screenshots. As in screenshots_test.dart, this checks nothing.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart' show OffsetLayer;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/studies/folders.dart';
import 'package:rooklab/studies/open_study.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/studies/study_cards.dart';
import 'package:rooklab/training/study_training.dart';

import '../test/flutter_test_config.dart';
import '../test/support/app.dart';

Future<void> _save(WidgetTester tester, String name) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
  await tester.pumpAndSettle();
  final layer = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
  await tester.runAsync(() async {
    final image = await layer.toImage(tester.binding.renderViews.first.paintBounds);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    File('build/screenshots/studies-$name.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(bytes!.buffer.asUint8List());
  });
}

void main() {
  setUpAll(() => testExecutable(() {}));
  for (final (name, size, theme) in [
    ('phone', Screens.phone, 'light'),
    ('small', Screens.smallPhone, 'dark'),
    ('desktop', Screens.desktop, 'light'),
    ('sideways', Screens.phoneSideways, 'light'),
  ]) {
    testWidgets(name, (tester) async {
      debugDisableShadows = false;
      if (size == Screens.desktop) debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      storePreferences({PreferenceKey.themeMode.storageKey: theme});
      await tester.startApp(screen: size, onBoard: false);
      final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
      final studies = container.read(studiesProvider.notifier);
      final folders = container.read(foldersProvider.notifier);
      await tester.openAt('/training/studies');
      await _save(tester, '$name-empty');
      final openings = folders.add('Openings');
      folders.add('Endings');
      folders.add('Tactics from my books');
      String add(
        String name,
        String pgn, {
        CardKind? cards,
        String? folder,
        Side side = Side.white,
        Set<String> tags = const {},
      }) => studies.add(
        name: name,
        game: readGame(pgn).game,
        side: side,
        cards: cards,
        folder: folder,
        tags: tags,
      );
      final spanish = add(
        'Spanish',
        '1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 (3... Nf6 4. O-O) 4. Ba4',
        cards: CardKind.opening,
        tags: {'open games'},
      );
      add(
        'Caro-Kann, the Advance',
        '1. e4 c6 2. d4 d5 3. e5 Bf5',
        side: Side.black,
        cards: CardKind.opening,
        folder: openings,
      );
      final ending = add(
        'Key squares',
        '4k3/8/4K3/4P3/8/8/8/8 w - - 0 1',
        cards: CardKind.goal,
        tags: {'pawns', 'endings'},
      );
      add('Morphy at the opera', '1. e4 e5 2. Nf3 d6 3. d4 Bg4 4. dxe5 Bxf3 5. Qxf3 dxe5 6. Bc4');
      final mate = add(
        'Back rank',
        '[FEN "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1"]\n\n1. Ra8#',
        cards: CardKind.lines,
      );
      final training = container.read(studyCardsProvider.notifier);
      training.finish(container.read(studyCardsProvider).of(mate).single, isSolved: true);
      await tester.openAt('/training');
      await _save(tester, '$name-today');
      await tester.openAt('/training/studies');
      await _save(tester, '$name-list');
      await tester.ensureVisible(find.text('Key squares', skipOffstage: false).first);
      await tester.pumpAndSettle();
      await tester.longPress(find.text('Key squares').first);
      await _save(tester, '$name-selected');
      await tester.openAt('/training/studies/study/$spanish');
      await _save(tester, '$name-study');
      await tester.openAt('/training/studies/train?studies=$ending');
      await _save(tester, '$name-goal');
      container.read(openStudyProvider)(spanish);
      await tester.pumpAndSettle();
      container.read(boardControllerProvider.notifier)
        ..toStart()
        ..forward();
      await _save(tester, '$name-board');
      await tester.chooseFromMenu('Work out the solution');
      await _save(tester, '$name-solution');
      await tester.tapAndSettle(find.text('Cancel'));
      container.read(boardControllerProvider.notifier).newGame();
      await tester.pumpAndSettle();
      await tester.chooseFromMenu('Keep as a study');
      await _save(tester, '$name-keep');
      debugDisableShadows = true;
      debugDefaultTargetPlatformOverride = null;
    });
  }
}
