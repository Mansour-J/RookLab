import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/engine/tablebases.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// Whether the engine looks at the position on the board.
final engineIsOnProvider = SettingProvider<bool>(
  () =>
      Setting(PreferenceKey.engineIsOn, choices: const {'on': true, 'off': false}, fallback: false),
);

/// How far the engine looks ahead before it stops, or null if it does not.
final engineDepthProvider = SettingProvider<int?>(
  () => Setting(
    PreferenceKey.engineDepth,
    choices: const {'12': 12, '16': 16, '20': 20, '24': 24, 'unlimited': null},
    fallback: 20,
  ),
);

/// How many positions the engine looks at before it stops, or null if nobody counts them.
final engineNodesProvider = SettingProvider<int?>(
  () => Setting(
    PreferenceKey.engineNodes,
    choices: {
      for (final nodes in const [...nodeCounts, null]) '${nodes ?? 'unlimited'}': nodes,
    },
    fallback: null,
  ),
);

/// What the user can choose from, wherever nodes are counted.
const nodeCounts = [
  ...[100000, 200000, 500000, 1000000, 2000000, 5000000, 10000000, 20000000, 50000000, 100000000],
];

/// How many moves the engine compares.
final engineLinesProvider = SettingProvider<int>(
  () => Setting(
    PreferenceKey.engineLines,
    choices: const {'1': 1, '2': 2, '3': 3, '4': 4, '5': 5},
    fallback: 3,
  ),
);

/// Whether an arrow on the board shows the best move.
final bestMoveArrowProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.bestMoveArrow,
    choices: const {'shown': true, 'hidden': false},
    fallback: true,
  ),
);

/// Whether an arrow on the board shows what the other side is up to.
final threatIsShownProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.threatIsShown,
    choices: const {'shown': true, 'hidden': false},
    fallback: false,
  ),
);

final enginePowerProvider = SettingProvider<EnginePower>(
  () => Setting(
    PreferenceKey.enginePower,
    choices: EnginePower.values.asNameMap(),
    fallback: EnginePower.half,
  ),
);

/// Whether the engine should need as little power as it can.
final savesPowerProvider = SettingProvider<bool>(
  () =>
      Setting(PreferenceKey.savesPower, choices: const {'on': true, 'off': false}, fallback: false),
);

/// The exact number of threads, or null if it follows from the [EnginePower]. Like the size of the memory it
/// suits this device only, so it is not in a backup.
final engineThreadsProvider = SettingProvider<int?>(
  () => Setting.free(
    PreferenceKey.engineThreads,
    read: _readNumber,
    write: _writeNumber,
    fallback: null,
  ),
);

/// In megabytes, or null if it follows from the number of threads.
final engineMemoryProvider = SettingProvider<int?>(
  () => Setting.free(
    PreferenceKey.engineMemory,
    read: _readNumber,
    write: _writeNumber,
    fallback: null,
  ),
);

const _automatic = 'automatic';

int? _readNumber(String text) => switch (int.tryParse(text)) {
  _ when text == _automatic => null,
  final number? when number > 0 => number,
  _ => throw FormatException('Not a number of something', text),
};

String _writeNumber(int? number) => number == null ? _automatic : '$number';

/// Whether the engine goes on with the position on the board while the window is hidden. On phones it
/// never does.
final thinksWhileHiddenProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.thinksWhileHidden,
    choices: const {'on': true, 'off': false},
    fallback: true,
  ),
);

/// Whether the engine leaves positions alone while nobody can see their board.
final restsWhileHiddenProvider = Provider<bool>(
  (ref) => ref.watch(engineDeviceProvider).isPhone || !ref.watch(thinksWhileHiddenProvider),
);

/// How much of the processor the engine may use.
enum EnginePower {
  low,
  half,
  full;

  /// With this many [processors]. Even at full power, one is left for the app itself.
  int threads(int processors) => switch (this) {
    low => 1,
    half => math.max(1, processors ~/ 2),
    full => math.max(1, processors - 1),
  };

  /// In megabytes. More threads fill the memory faster.
  static int memory(int threads, {required bool isPhone}) =>
      isPhone ? math.min(threads * 16, 64) : (threads * 16).clamp(64, 256);
}

/// How much of the device the engine gets.
typedef EngineSize = ({
  int threads,

  /// In megabytes.
  int memory,

  /// The memory if nobody chooses it, which is there on every device.
  int ordinaryMemory,
});

final engineSizeProvider = Provider<EngineSize>((ref) {
  final EngineDevice(:processors, :isPhone, :memorySizes) = ref.watch(engineDeviceProvider);
  final threads = ref.watch(savesPowerProvider)
      ? 1
      : math.min(
          ref.watch(engineThreadsProvider) ?? ref.watch(enginePowerProvider).threads(processors),
          processors,
        );
  final ordinary = EnginePower.memory(threads, isPhone: isPhone);
  final memory = ref.watch(engineMemoryProvider);
  return (
    threads: threads,
    memory: memory == null ? ordinary : math.min(memory, memorySizes.last),
    ordinaryMemory: ordinary,
  );
});

/// What is left of a limit for analysis when the app saves power.
final thriftProvider = Provider<EngineLimit Function(EngineLimit limit)>(
  (ref) => ref.watch(savesPowerProvider)
      ? (limit) => limit.within(const Duration(seconds: 5))
      : (limit) => limit,
);

/// When the engine is done with the position on the board.
final boardLimitProvider = Provider<EngineLimit>(
  (ref) => ref.watch(thriftProvider)(
    EngineLimit(depth: ref.watch(engineDepthProvider), nodes: ref.watch(engineNodesProvider)),
  ),
);

/// How to start the engine. Tests replace it.
final engineConnectorProvider = Provider<Future<EngineConnection> Function()>(
  (ref) =>
      () => connectToStockfish(switch (ref.read(downloadsProvider)[Download.stockfish]) {
        Downloaded(:final file) => file,
        _ => null,
      }),
);

/// Hears why Stockfish has broken down. The app overrides it.
final onEngineFailureProvider = Provider<void Function(EngineException reason)>((ref) => (_) {});

/// The engine. It runs for as long as someone watches this. If it has to be downloaded first, the user is
/// asked, and this waits. Has a [MissingDownload] as its error if they do not want that.
final engineProvider = FutureProvider.autoDispose<Engine>(
  (ref) async {
    if (!ref.watch(isReadyProvider(Download.stockfish))) {
      await ref.read(wantedDownloadsProvider.notifier).ask(Download.stockfish);
      // Now that it is there, this starts again.
      return Completer<Engine>().future;
    }
    ref.onDispose(ref.read(downloadsProvider.notifier).use(Download.stockfish, ref.invalidateSelf));
    final starting = _start(
      ref.watch(engineConnectorProvider),
      ref.watch(engineSizeProvider),
      tables: tablebasePathFor(ref),
      troubles: ref.read(engineTroublesProvider.notifier),
      isNeeded: () => ref.mounted,
      onFailure: ref.read(onEngineFailureProvider),
    );
    // It may no longer be needed by the time it has started.
    ref.onDispose(() => starting.then((engine) => engine.close()).ignore());
    return starting;
  },
  // Trying again is up to the user.
  retry: (_, _) => null,
);

/// Starts Stockfish with what the user has chosen, and without the part of it that does not work.
Future<Engine> _start(
  Future<EngineConnection> Function() connect,
  EngineSize size, {
  required Future<String?>? tables,
  required EngineTroubles troubles,
  required bool Function() isNeeded,
  required void Function(EngineException reason) onFailure,
}) async {
  final path = tables == null ? null : await tables;
  Future<Engine> start(int memory) => Engine.start(
    connect,
    threads: size.threads,
    memory: memory,
    tables: path,
    onFailure: onFailure,
  );
  if (size.memory == size.ordinaryMemory || troubles.has(EngineTrouble.memory)) {
    return start(size.ordinaryMemory);
  }
  try {
    return await start(size.memory);
  } on EngineException {
    // Stockfish ends if it does not get the memory that it asks for.
    final engine = await start(size.ordinaryMemory);
    // By now the user may have chosen less.
    if (isNeeded()) troubles.add(EngineTrouble.memory);
    return engine;
  }
}
