import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/studies/keep_studies.dart';
import 'package:rooklab/studies/studies.dart';

void main() {
  test('keeps several in the inbox', () async {
    final database = openTemporaryDatabase();
    addTearDown(database.close);
    final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(database)]);
    addTearDown(container.dispose);
    final isKept = await container.read(keepStudiesProvider)([
      (name: 'First', game: Game(), side: Side.white),
      (name: 'Second', game: Game(), side: Side.black),
    ]);
    expect(isKept, isTrue);
    expect(
      [for (final it in container.read(studiesProvider)) (it.name, it.side, it.folder)],
      [('First', Side.white, null), ('Second', Side.black, null)],
    );
  });
}
