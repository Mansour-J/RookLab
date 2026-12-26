import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_connection.dart';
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

/// How far the engine looks ahead when it analyses a whole game.
final gameDepthProvider = SettingProvider<int>(
  () =>
      Setting(PreferenceKey.gameDepth, choices: const {'12': 12, '16': 16, '20': 20}, fallback: 16),
);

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

/// How to start the engine. Tests replace it.
final engineConnectorProvider = Provider<Future<EngineConnection> Function()>(
  (ref) =>
      () => connectToStockfish(switch (ref.read(downloadsProvider)[Download.stockfish]) {
        Downloaded(:final file) => file,
        _ => null,
      }),
);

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
    final threads = ref.watch(enginePowerProvider).threads(Platform.numberOfProcessors);
    final memory = EnginePower.memory(threads, isPhone: Platform.isAndroid || Platform.isIOS);
    final starting = Engine.start(
      ref.watch(engineConnectorProvider),
      threads: threads,
      memory: memory,
    );
    // It may no longer be needed by the time it has started.
    ref.onDispose(() => starting.then((engine) => engine.close()).ignore());
    return starting;
  },
  // Trying again is up to the user.
  retry: (_, _) => null,
);
