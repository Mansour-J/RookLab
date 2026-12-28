import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/app.dart' show storePreferences;
import '../support/downloads.dart';
import '../support/engine.dart';

void main() {
  setUp(() {
    storePreferences({});
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
  });

  Future<ProviderContainer> open(FakeDownloads downloads, [List<Override> more = const []]) async {
    final container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(await openPreferences()),
        downloadStoreProvider.overrideWithValue(downloads),
        ...more,
      ],
    );
    addTearDown(container.dispose);
    container
      // As the question on the screen does, which is there first.
      ..listen(wantedDownloadsProvider, (_, _) {})
      ..listen(engineProvider, (_, _) {});
    return container;
  }

  test('starts the program that was downloaded', () async {
    // It is not really there, and the error tells what was looked for.
    final downloads = FakeDownloads({Download.stockfish});
    final container = await open(downloads);
    await expectLater(
      container.read(engineProvider.future),
      throwsA(
        isA<ProcessException>().having(
          (it) => it.executable,
          'executable',
          downloads.find(Download.stockfish)!.path,
        ),
      ),
    );
  });

  test('starts as soon as it is downloaded', () async {
    final downloads = FakeDownloads();
    final fake = FakeEngine();
    final container = await open(downloads, [
      engineConnectorProvider.overrideWithValue(() async => fake),
    ]);
    Engine? engine;
    container.read(engineProvider.future).then((it) => engine = it).ignore();
    await pumpEventQueue();
    expect(container.read(wantedDownloadsProvider), {Download.stockfish});
    container.read(downloadsProvider.notifier).start(Download.stockfish);
    await pumpEventQueue();
    expect(fake.commands, isEmpty);
    downloads.finish(Download.stockfish);
    await pumpEventQueue();
    expect(engine, isNotNull);
  });
}
