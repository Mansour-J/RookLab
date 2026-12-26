import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/signals/sound_player.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

final soundIsOnProvider = SettingProvider<bool>(
  () => Setting(PreferenceKey.soundIsOn, choices: const {'on': true, 'off': false}, fallback: true),
);

final soundSetProvider = SettingProvider<SoundSet>(
  () => Setting(
    PreferenceKey.soundSet,
    choices: SoundSet.values.asNameMap(),
    fallback: SoundSet.wood,
  ),
);

final vibrationIsOnProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.vibrationIsOn,
    choices: const {'on': true, 'off': false},
    fallback: true,
  ),
);

/// Our own sounds, and those of Lichess that are free software. The names are those of the folders.
enum SoundSet {
  /// Made by `tool/make_sounds.dart`.
  wood,
  sfx,
  piano,
  nes,
  futuristic;

  String assetOf(Sound sound) => 'assets/sounds/$name/${sound.name}.mp3';
}

/// Every [SoundSet] has all of these. The names are those of the files.
enum Sound { move, capture, check, genericNotify, lowTime, victory, defeat, draw }

/// Something that the user can hear or feel.
enum Signal {
  /// Something was chosen, or the board shows another position.
  select(null, HapticFeedback.selectionClick),
  gameStart(Sound.genericNotify, HapticFeedback.mediumImpact),
  gameWon(Sound.victory, HapticFeedback.successNotification),
  gameLost(Sound.defeat, HapticFeedback.heavyImpact),
  gameDrawn(Sound.draw, HapticFeedback.mediumImpact),
  lowTime(Sound.lowTime, HapticFeedback.warningNotification),
  solved(Sound.genericNotify, HapticFeedback.successNotification),

  /// Not every set has a sound for this.
  wrong(null, HapticFeedback.errorNotification);

  const Signal(this._sound, this._vibrate);

  final Sound? _sound;
  final Future<void> Function() _vibrate;
}

final signalsProvider = Provider<Signals>(Signals.new);

/// Gives sounds and vibrations, as far as the user wants them.
class Signals {
  Signals(this._ref) {
    if (_ref.read(soundIsOnProvider)) _prepare();
    _ref
      ..listen(soundIsOnProvider, (_, isOn) {
        if (isOn) _prepare();
      })
      ..listen(soundSetProvider, (_, _) => _prepare());
  }

  final Ref _ref;

  /// Whether this is a device to hold in the hand.
  static bool get canVibrate => switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => true,
    _ => false,
  };

  void give(Signal signal) {
    if (signal._sound case final sound?) play(sound);
    _vibrate(signal._vibrate);
  }

  /// For a move that the board shows. It feels stronger the more it matters.
  void giveMove({required bool isCapture, required bool isCheck}) {
    play(isCapture ? Sound.capture : Sound.move);
    if (isCheck) play(Sound.check);
    _vibrate(switch (null) {
      _ when isCheck => HapticFeedback.heavyImpact,
      _ when isCapture => HapticFeedback.mediumImpact,
      _ => HapticFeedback.lightImpact,
    });
  }

  void play(Sound sound) {
    if (!_ref.read(soundIsOnProvider)) return;
    _ref.read(soundPlayerProvider).play(_ref.read(soundSetProvider).assetOf(sound));
  }

  void _prepare() =>
      _ref.read(soundPlayerProvider).prepare(Sound.values.map(_ref.read(soundSetProvider).assetOf));

  void _vibrate(Future<void> Function() vibrate) {
    if (canVibrate && _ref.read(vibrationIsOnProvider)) unawaited(vibrate());
  }
}
