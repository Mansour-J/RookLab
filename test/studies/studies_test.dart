import 'package:clock/clock.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/study_table.dart';
import 'package:rooklab/studies/studies.dart';

void main() {
  late ProviderContainer container;

  /// As if the app were opened again.
  ProviderContainer again() {
    final next = ProviderContainer(
      overrides: [databaseProvider.overrideWithValue(container.read(databaseProvider))],
    );
    addTearDown(next.dispose);
    return next;
  }

  setUp(() {
    final database = openTemporaryDatabase();
    addTearDown(database.close);
    container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(database)]);
    addTearDown(container.dispose);
  });

  Studies studies() => container.read(studiesProvider.notifier);

  test('keeps a position with everything about it', () {
    const fen = '4k3/8/8/8/8/8/4P3/4K3 b - - 0 1';
    final id = withClock(
      Clock.fixed(DateTime(2027, 1, 2)),
      () => studies().add(
        name: 'Pawn ending',
        game: readGame(fen).game,
        side: Side.black,
        tags: {'endgame', 'pawns'},
      ),
    );

    final kept = again().read(studyProvider(id))!;
    expect(kept.name, 'Pawn ending');
    expect(kept.game.position.fen, fen);
    expect(kept.side, Side.black);
    expect(kept.tags, {'endgame', 'pawns'});
    expect(kept.folder, isNull);
    expect(kept.addedAt, DateTime(2027, 1, 2));
    expect(kept.openedAt, isNull);
  });

  test('keeps variations and comments, and what is changed', () {
    final id = studies().add(name: 'Mine', game: Game(), side: Side.white);
    studies().change(
      id,
      (study) => study.copyWith(
        name: 'Spanish',
        game: readGame('1. e4 {best} e5 (1... c5) 2. Nf3 *').game,
        folder: () => 'openings',
        openedAt: DateTime(2027),
      ),
    );

    final kept = again().read(studyProvider(id))!;
    expect(kept.name, 'Spanish');
    expect(kept.pgn, contains('1. e4 { best } e5 ( 1... c5 ) 2. Nf3'));
    expect(kept.folder, 'openings');
    expect(kept.openedAt, DateTime(2027));
    studies().change(id, (study) => study.copyWith(folder: () => null));
    final undo = studies().change(id, (study) => study.copyWith(name: 'Ruy Lopez'));
    expect(studies().find(id)!.folder, isNull);
    undo();
    expect(again().read(studyProvider(id))!.name, 'Spanish');
  });

  test('deletes one, and brings it back to its place', () {
    final ids = [
      for (final name in ['a', 'b', 'c']) studies().add(name: name, game: Game(), side: Side.white),
    ];
    final undo = studies().delete(ids[1]);
    expect([for (final it in again().read(studiesProvider)) it.name], ['a', 'c']);
    undo();
    expect([for (final it in container.read(studiesProvider)) it.name], ['a', 'b', 'c']);
    expect(again().read(studiesProvider), hasLength(3));
    studies().delete('nothing')();
    studies().change('nothing', (study) => study)();
    expect(container.read(studiesProvider), hasLength(3));
  });

  test('keeps folders by their names, one in another', () {
    final table = StudyTable(container.read(databaseProvider));
    void save(String id, String name, [String? parent]) =>
        table.saveFolder((id: id, parent: parent, name: name), now: DateTime(2027));
    save('1', 'openings');
    save('2', 'Endgames');
    save('3', 'rooks', '2');
    expect(table.readFolders(), [
      (id: '2', parent: null, name: 'Endgames'),
      (id: '1', parent: null, name: 'openings'),
      (id: '3', parent: '2', name: 'rooks'),
    ]);
    save('3', 'Rook endings');
    table.deleteFolder('1', now: DateTime(2027));
    expect(table.readFolders(), [
      (id: '2', parent: null, name: 'Endgames'),
      (id: '3', parent: null, name: 'Rook endings'),
    ]);
  });
}
