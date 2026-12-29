import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// What the device lets an engine do. Tests replace it.
final engineDeviceProvider = Provider<EngineDevice>((ref) => EngineDevice.current());

final class EngineDevice {
  const EngineDevice({
    required this.name,
    required this.processors,
    this.isPhone = false,
    this.isUnrestricted = false,
  });

  factory EngineDevice.current() => EngineDevice(
    name: Platform.localHostname,
    processors: Platform.numberOfProcessors,
    isPhone: Platform.isAndroid || Platform.isIOS,
    isUnrestricted: Platform.isWindows || Platform.isLinux,
  );

  /// What the computer is called.
  final String name;

  final int processors;

  /// There the engine is a part of the app, and takes the app with it if there is not enough memory.
  final bool isPhone;

  /// Whether the app may read any folder and start any program. A Mac keeps it in a sandbox.
  final bool isUnrestricted;

  /// How much memory the user can give to the engine, in megabytes. Engines want powers of two.
  List<int> get memorySizes => [
    for (var size = 16; size <= (isPhone ? 128 : 4096); size *= 2) size,
  ];
}
