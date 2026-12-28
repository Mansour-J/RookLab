import 'package:chessground/chessground.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/storage/preferences.dart';

import '../support/app.dart';

Future<ProviderContainer> _open() async {
  final container = ProviderContainer(
    overrides: [preferencesProvider.overrideWithValue(await openPreferences())],
  );
  addTearDown(container.dispose);
  return container;
}

Set<PieceDesign> get _loaded => {
  for (final design in PieceDesign.values)
    if (ChessgroundImages.instance.isAllLoaded(design.assets)) design,
};

void main() {
  setUp(() => storePreferences({}));

  testWidgets('new pieces replace the old ones once their images are there', (tester) async {
    final container = (await tester.runAsync(_open))!;
    await tester.runAsync(PieceDesign.cburnett.load);
    expect(container.read(pieceDesignProvider), PieceDesign.cburnett);

    await tester.runAsync(() async {
      final change = container.read(pieceDesignProvider.notifier).select(PieceDesign.celtic);
      expect(container.read(pieceDesignProvider), PieceDesign.cburnett);
      await change;
    });
    expect(container.read(pieceDesignProvider), PieceDesign.celtic);
    expect(_loaded, {PieceDesign.cburnett, PieceDesign.celtic});
    // The old ones are drawn until the next frame.
    await tester.pumpWidget(const SizedBox());
    expect(_loaded, {PieceDesign.celtic});
  });

  testWidgets('the last pieces chosen are used, whatever is loaded first', (tester) async {
    final container = (await tester.runAsync(_open))!;
    await tester.runAsync(PieceDesign.cburnett.load);
    final setting = container.read(pieceDesignProvider.notifier);
    for (final choices in [
      [PieceDesign.celtic, PieceDesign.staunty, PieceDesign.kosal],
      [PieceDesign.monarchy, PieceDesign.kosal],
      [PieceDesign.merida, PieceDesign.cburnett, PieceDesign.merida],
    ]) {
      await tester.runAsync(() => Future.wait(choices.map(setting.select)));
      await tester.pumpWidget(const SizedBox());
      expect(container.read(pieceDesignProvider), choices.last);
      expect(_loaded, {choices.last});
    }
  });

  test('the names that choices are stored under have not changed', () async {
    // Renaming one would silently reset the setting for everybody who chose it.
    final container = await _open();
    expect(
      [
        for (final setting in [
          boardDesignProvider,
          boardBorderProvider,
          pieceDesignProvider,
          coordinatesProvider,
          moveSpeedProvider,
        ])
          container.read(setting.notifier).choices.keys.join(' '),
      ],
      [
        startsWith('petrol walnut blue green plum grey marble slate sand cherry asphalt1 '),
        'shown hidden',
        startsWith('cburnett merida kosal staunty monarchy celtic alfarishy '),
        'shown hidden',
        'instant fast normal slow',
      ],
    );
  });
}
