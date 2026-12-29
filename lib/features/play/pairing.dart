import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// Who plays whom.
enum Pairing {
  /// The user against the computer.
  computer,

  /// Two people who share this device.
  people,

  /// Two opponents, while the user watches.
  bots,
}

extension PairingOf on GameSetup {
  Pairing get pairing => switch ((white, black)) {
    (Person(), Person()) => Pairing.people,
    (Opponent(), Opponent()) => Pairing.bots,
    _ => Pairing.computer,
  };
}

/// What the user chose the last time.
final pairingProvider = SettingProvider<Pairing>(
  () => Setting(
    PreferenceKey.playPairing,
    choices: Pairing.values.asNameMap(),
    fallback: Pairing.computer,
  ),
);
