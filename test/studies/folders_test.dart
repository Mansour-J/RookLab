import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/studies/folders.dart';
import 'package:rooklab/studies/studies.dart';

void main() {
  late ProviderContainer container;

  setUp(() {
    final database = openTemporaryDatabase();
    addTearDown(database.close);
    container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(database)]);
    addTearDown(container.dispose);
  });

  Folders folders() => container.read(foldersProvider.notifier);
  FolderTree tree() => container.read(foldersProvider);
  List<String> namesBelow(String? id) => [for (final folder in tree().below(id)) folder.name];
  String study(String name, String? folder) => container
      .read(studiesProvider.notifier)
      .add(name: name, game: Game(), side: Side.white, folder: folder);
  String? placeOfStudy(String id) =>
      placeOf(container.read(studiesProvider.notifier).find(id)!, tree());

  test('puts folders into folders, and finds the way back', () {
    final endgames = folders().add('Endgames');
    final rooks = folders().add('Rooks', parent: endgames);
    final lucena = folders().add('Lucena', parent: rooks);
    folders().add('Openings');
    expect(namesBelow(null), ['Endgames', 'Openings']);
    expect(namesBelow(endgames), ['Rooks']);
    expect([for (final it in tree().pathTo(lucena)) it.name], ['Endgames', 'Rooks', 'Lucena']);
    expect(tree().pathTo(null), isEmpty);
    expect(tree().within(endgames), {endgames, rooks, lucena});

    folders()
      ..rename(rooks, 'Rook endings')
      ..move(lucena, null);
    expect(namesBelow(endgames), ['Rook endings']);
    expect(namesBelow(null), ['Endgames', 'Lucena', 'Openings']);
  });

  test('never puts a folder into itself', () {
    final outer = folders().add('Outer');
    final inner = folders().add('Inner', parent: outer);
    folders()
      ..move(outer, inner)
      ..move(outer, outer);
    expect(namesBelow(null), ['Outer']);
    expect(namesBelow(outer), ['Inner']);
  });

  test('shows folders at the top that have lost their place', () {
    // This is what two backups can leave behind.
    final tree = FolderTree(const [
      (id: 'a', parent: 'b', name: 'A'),
      (id: 'b', parent: 'a', name: 'B'),
      (id: 'c', parent: 'gone', name: 'C'),
    ]);
    expect([for (final it in tree.below(null)) it.name], ['A', 'B', 'C']);
    expect(tree.pathTo('a'), hasLength(1));
  });

  test('deletes a folder with what is in it, and brings all of it back', () {
    final outer = folders().add('Outer');
    final inner = folders().add('Inner', parent: outer);
    final ids = [study('In it', outer), study('Below', inner), study('Elsewhere', null)];
    final restore = folders().delete(outer);
    expect(tree().all, isEmpty);
    expect([for (final it in container.read(studiesProvider)) it.name], ['Elsewhere']);
    restore();
    expect(
      [for (final it in container.read(studiesProvider)) it.name],
      ['In it', 'Below', 'Elsewhere'],
    );
    expect([for (final id in ids) placeOfStudy(id)], [outer, inner, null]);
  });

  test('a study is in the inbox if its folder is gone', () {
    expect(placeOfStudy(study('Lost', 'gone')), isNull);
  });
}
