import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/engine/tablebases.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/app.dart' show storePreferences;
import '../support/downloads.dart';
import '../support/engine.dart';
import '../support/files.dart';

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

  group('gets as much of the device', () {
    Future<(int, int)> size(
      Map<PreferenceKey, String> settings, {
      int processors = 8,
      bool isPhone = false,
    }) async {
      storePreferences({
        for (final MapEntry(:key, :value) in settings.entries) key.storageKey: value,
      });
      final container = await open(FakeDownloads(), [
        engineDeviceProvider.overrideWithValue(
          EngineDevice(name: 'here', processors: processors, isPhone: isPhone),
        ),
      ]);
      final (:threads, :memory, ordinaryMemory: _) = container.read(engineSizeProvider);
      return (threads, memory);
    }

    test('as the user has said', () async {
      expect(await size({}), (4, 64));
      expect(await size({PreferenceKey.enginePower: 'full'}), (7, 112));
      // An exact number counts for more, but there may be fewer by now.
      expect(await size({PreferenceKey.engineThreads: '6'}), (6, 96));
      expect(await size({PreferenceKey.engineThreads: '32'}), (8, 128));
      expect(await size({PreferenceKey.engineMemory: '1024'}), (4, 1024));
      expect(await size({PreferenceKey.engineThreads: 'automatic'}), (4, 64));
      for (final damaged in ['0', '-1', 'many', '']) {
        expect(await size({PreferenceKey.engineThreads: damaged}), (4, 64), reason: damaged);
      }
    });

    test('as a phone can spare', () async {
      expect(await size({PreferenceKey.engineMemory: '4096'}, isPhone: true), (4, 128));
      expect(await size({PreferenceKey.enginePower: 'full'}, isPhone: true), (7, 64));
    });

    test('as it needs while the app saves power', () async {
      expect(await size({PreferenceKey.savesPower: 'on'}), (1, 64));
      expect(await size({PreferenceKey.savesPower: 'on', PreferenceKey.engineThreads: '6'}), (
        1,
        64,
      ));
    });
  });

  group('stops with the position on the board', () {
    Future<EngineLimit> limit(Map<PreferenceKey, String> settings) async {
      storePreferences({
        for (final MapEntry(:key, :value) in settings.entries) key.storageKey: value,
      });
      return (await open(FakeDownloads())).read(boardLimitProvider);
    }

    test('at the depth, at a number of nodes, or after five seconds', () async {
      expect(await limit({}), const EngineLimit(depth: 20));
      expect(
        await limit({PreferenceKey.engineNodes: '1000000', PreferenceKey.engineDepth: 'unlimited'}),
        const EngineLimit(nodes: 1000000),
      );
      expect(
        await limit({PreferenceKey.savesPower: 'on', PreferenceKey.engineNodes: '1000000'}),
        const EngineLimit(depth: 20, time: Duration(seconds: 5), nodes: 1000000),
      );
      expect(await limit({PreferenceKey.engineDepth: 'unlimited'}), EngineLimit.none);
    });
  });

  test('starts with less if there is not enough memory, and tells about it once', () async {
    storePreferences({PreferenceKey.engineMemory.storageKey: '4096'});
    final started = <FakeEngine>[];
    final container = await open(FakeDownloads({Download.stockfish}), [
      engineDeviceProvider.overrideWithValue(const EngineDevice(name: 'here', processors: 8)),
      engineConnectorProvider.overrideWithValue(() async {
        final fake = _HungryEngine();
        started.add(fake);
        return fake;
      }),
    ]);
    await container.read(engineProvider.future);
    expect(started, hasLength(2));
    expect(started.last.commands, contains('setoption name Hash value 64'));
    expect(container.read(engineTroublesProvider), {EngineTrouble.memory});

    // Another start does not try that again, but another choice does.
    container.invalidate(engineProvider);
    await container.read(engineProvider.future);
    expect(started, hasLength(3));
    await container.read(engineMemoryProvider.notifier).select(2048);
    await container.read(engineProvider.future);
    expect(container.read(engineTroublesProvider), isEmpty);
    expect(started.last.commands, contains('setoption name Hash value 2048'));
  });

  group('looks for tablebases', () {
    Future<(FakeEngine, ProviderContainer)> start(String folder) async {
      storePreferences({PreferenceKey.tablebaseFolder.storageKey: folder});
      final fake = FakeEngine();
      final container = await open(FakeDownloads({Download.stockfish}), [
        engineDeviceProvider.overrideWithValue(
          const EngineDevice(name: 'here', processors: 8, isUnrestricted: true),
        ),
        engineConnectorProvider.overrideWithValue(() async => fake),
      ]);
      await container.read(engineProvider.future);
      return (fake, container);
    }

    test('where the user has them', () async {
      final folder = useTemporaryFolder();
      File('${folder.path}/KQvK.rtbw').writeAsBytesSync(Uint8List(80));
      final (fake, container) = await start(folder.path);
      expect(fake.commands, contains('setoption name SyzygyPath value ${folder.path}'));
      expect(container.read(engineTroublesProvider), isEmpty);
    });

    test('and does without them if they are gone', () async {
      final (fake, container) = await start('${useTemporaryFolder().path}/gone');
      expect(fake.commands.where((command) => command.contains('Syzygy')), isEmpty);
      expect(container.read(engineTroublesProvider), {EngineTrouble.tablebases});
      await container.read(tablebaseFolderProvider.notifier).select(null);
      expect(container.read(engineTroublesProvider), isEmpty);
    });
  });
}

/// Ends when it is told to take more memory than there is, as Stockfish does.
class _HungryEngine extends FakeEngine {
  @override
  void send(String command) {
    super.send(command);
    if (command == 'setoption name Hash value 4096') die();
  }
}
