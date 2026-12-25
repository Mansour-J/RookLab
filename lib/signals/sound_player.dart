import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_soloud/flutter_soloud.dart';

/// Tests replace it, because there is nobody to listen.
final soundPlayerProvider = Provider<SoundPlayer>((ref) => SoundPlayer());

/// Plays sounds from the assets. Several can be heard at the same time.
class SoundPlayer {
  final _sounds = <String, Future<AudioSource>>{};
  Future<void>? _start;
  bool _hasFailed = false;

  /// Loads [assets], so that the first of them does not come late.
  void prepare(Iterable<String> assets) {
    for (final asset in assets) {
      unawaited(_try(() => _load(asset)));
    }
  }

  void play(String asset) => unawaited(
    _try(() async {
      final sound = await _load(asset);
      SoLoud.instance.play(sound);
    }),
  );

  Future<AudioSource> _load(String asset) async {
    await (_start ??= SoLoud.instance.init());
    return _sounds[asset] ??= SoLoud.instance.loadAsset(asset);
  }

  /// A device without a loudspeaker is no reason to bother the user. It may get one, so the next sound
  /// tries again.
  Future<void> _try(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (error, stackTrace) {
      _start = null;
      _sounds.clear();
      if (_hasFailed) return;
      _hasFailed = true;
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'RookLab',
          context: ErrorDescription('while playing a sound'),
        ),
      );
    }
  }
}
