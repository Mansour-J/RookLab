import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/preferences.dart';

import '../support/app.dart';

/// The app as it is after a start with what was stored before.
Future<ProviderContainer> _start() async {
  final database = openTemporaryDatabase();
  addTearDown(database.close);
  final container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(database),
      preferencesProvider.overrideWithValue(await openPreferences()),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

extension on ProviderContainer {
  MarkSettings get marks => read(markSettingsProvider);
  MarkSettingsController get controller => read(markSettingsProvider.notifier);
}

void main() {
  setUp(() => storePreferences({}));

  test('everything is off at first', () async {
    final app = await _start();
    expect(app.marks.kinds, isEmpty);
    expect(app.marks.places, isEmpty);
    for (final place in MarkPlace.values) {
      expect(app.marks.at(place), isEmpty);
    }
  });

  test('the first kind that is turned on can be seen on the analysis board', () async {
    final app = await _start();
    await app.controller.turn(MarkKind.pin, isOn: true);
    expect(app.marks.places, {MarkPlace.analysing});
    expect(app.marks.at(MarkPlace.analysing), {MarkKind.pin});
    expect(app.marks.at(MarkPlace.playing), isEmpty);
    // Until somebody chooses, there is no place without a kind.
    await app.controller.turn(MarkKind.pin, isOn: false);
    expect(app.marks.places, isEmpty);
  });

  test('a place can be added to the first one, and that one turned off', () async {
    final app = await _start();
    await app.controller.turn(MarkKind.pin, isOn: true);
    await app.controller.show(MarkPlace.playing, isOn: true);
    expect(app.marks.places, {MarkPlace.playing, MarkPlace.analysing});
    await app.controller.show(MarkPlace.analysing, isOn: false);
    await app.controller.show(MarkPlace.playing, isOn: false);
    expect(app.marks.places, isEmpty);
    // It stays as it was chosen, now that somebody has.
    await app.controller.turn(MarkKind.trapped, isOn: true);
    expect(app.marks.places, isEmpty);
  });

  test('all of it is there again after a restart', () async {
    final app = await _start();
    for (final kind in MarkKind.values) {
      await app.controller.turn(kind, isOn: true);
    }
    for (final place in MarkPlace.values) {
      await app.controller.show(place, isOn: true);
    }
    final later = await _start();
    expect(later.marks.kinds, MarkKind.values.toSet());
    expect(later.marks.places, MarkPlace.values.toSet());

    for (final kind in MarkKind.values) {
      await later.controller.turn(kind, isOn: false);
    }
    await later.controller.show(MarkPlace.retrying, isOn: false);
    final muchLater = await _start();
    expect(muchLater.marks.kinds, isEmpty);
    expect(muchLater.marks.places, {MarkPlace.playing, MarkPlace.analysing});
  });

  test(
    'whoever showed the threat in version 1.8.0 or 1.9.0 still sees it, and nothing else',
    () async {
      storePreferences({'engine.threat': 'shown'});
      final app = await _start();
      expect(app.marks.at(MarkPlace.analysing), {MarkKind.bestMove});
      expect(app.marks.at(MarkPlace.playing), isEmpty);
      expect(app.marks.at(MarkPlace.retrying), isEmpty);

      storePreferences({'engine.threat': 'hidden'});
      expect((await _start()).marks.kinds, isEmpty);
    },
  );

  test('a backup of version 1.8.0 or 1.9.0 brings the threat along, and leaves the rest', () async {
    // These versions knew no other marks.
    storePreferences({'engine.threat': 'shown'});
    final backup = (await _start()).read(backupProvider).make();

    storePreferences({});
    final fresh = await _start();
    expect(fresh.marks.kinds, isEmpty);
    await fresh.read(backupProvider).restore(backup);
    expect(fresh.marks.at(MarkPlace.analysing), {MarkKind.bestMove});
    expect(fresh.marks.at(MarkPlace.playing), isEmpty);

    storePreferences({'marks.kinds': 'pin', 'marks.places': 'playing'});
    final used = await _start();
    expect(used.marks.kinds, {MarkKind.pin});
    await used.read(backupProvider).restore(backup);
    expect(used.marks.kinds, {MarkKind.pin, MarkKind.bestMove});
    expect(used.marks.places, {MarkPlace.playing});
  });

  test('marks go along to another device in a backup', () async {
    storePreferences({'marks.kinds': 'pin,trapped', 'marks.places': 'retrying'});
    final backup = (await _start()).read(backupProvider).make();
    storePreferences({});
    final other = await _start();
    await other.read(backupProvider).restore(backup);
    expect(other.marks.at(MarkPlace.retrying), {MarkKind.pin, MarkKind.trapped});
    expect(other.marks.at(MarkPlace.analysing), isEmpty);
  });

  test('names that this version does not know are left out', () async {
    storePreferences({'marks.kinds': 'pin,zugzwang,trapped', 'marks.places': 'playing,television'});
    final app = await _start();
    expect(app.marks.at(MarkPlace.playing), {MarkKind.pin, MarkKind.trapped});
    expect(app.marks.places, {MarkPlace.playing});
  });

  test('a kind can be turned on for a place that is off', () async {
    storePreferences({'marks.kinds': 'pin', 'marks.places': 'playing'});
    final app = await _start();
    await app.controller.turnOnAt(MarkPlace.analysing, MarkKind.bestMove);
    expect(app.marks.at(MarkPlace.analysing), {MarkKind.pin, MarkKind.bestMove});
    expect(app.marks.places, {MarkPlace.playing, MarkPlace.analysing});
  });

  test('the names that choices are stored under have not changed', () {
    expect(MarkKind.values.map((kind) => kind.name), [
      'undefended',
      'mateThreat',
      'discoveredAttack',
      'bestMove',
      'pin',
      'kingInReach',
      'unsupported',
      'backwardPawn',
      'isolatedPawn',
      'passedPawn',
      'mobility',
      'trapped',
    ]);
    expect(MarkPlace.values.map((place) => place.name), ['playing', 'analysing', 'retrying']);
  });
}
