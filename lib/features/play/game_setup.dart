import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/maia/maia.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// Who the user plays against.
sealed class Opponent {
  const Opponent();

  /// As it is called in the game. Names are the same in every language.
  String get name;
}

/// Plays like people with a [rating] on Lichess do.
final class MaiaOpponent extends Opponent {
  const MaiaOpponent(this.rating);

  final int rating;

  @override
  String get name => 'Maia $rating';
}

/// Calculates, but not always as far as it could, and it does not always play the best it finds.
final class StockfishOpponent extends Opponent {
  const StockfishOpponent(this.level);

  /// From 1 to [levels].
  final int level;

  static const _levels = <({int skill, int? depth, int milliseconds})>[
    (skill: 0, depth: 1, milliseconds: 100),
    (skill: 1, depth: 2, milliseconds: 100),
    (skill: 3, depth: 3, milliseconds: 200),
    (skill: 6, depth: 5, milliseconds: 300),
    (skill: 9, depth: 7, milliseconds: 400),
    (skill: 12, depth: 10, milliseconds: 500),
    (skill: 16, depth: 14, milliseconds: 1000),
    (skill: EngineTask.fullSkill, depth: null, milliseconds: 2000),
  ];

  static final levels = _levels.length;

  int get skill => _levels[level - 1].skill;
  int? get depth => _levels[level - 1].depth;

  /// How long it thinks at most, with this much [left] on its clock.
  Duration thinkingTime(Duration? left) {
    final most = Duration(milliseconds: _levels[level - 1].milliseconds);
    return left == null || left ~/ 20 > most ? most : left ~/ 20;
  }

  @override
  String get name => 'Stockfish level $level';
}

/// How much time each side has.
final class TimeControl {
  const TimeControl(this.minutes, this.increment);

  final int minutes;

  /// What a side gets for each move, in seconds.
  final int increment;

  /// As it is usually written, such as `3+2`.
  String get name => '$minutes+$increment';

  @override
  bool operator ==(Object other) =>
      other is TimeControl && other.minutes == minutes && other.increment == increment;

  @override
  int get hashCode => Object.hash(minutes, increment);
}

final class GameSetup {
  const GameSetup({required this.opponent, required this.side, required this.timeControl});

  final Opponent opponent;

  /// The side of the user.
  final Side side;

  /// Null for a game without a clock.
  final TimeControl? timeControl;
}

enum OpponentKind { maia, stockfish }

/// In which order the pieces start.
enum StartKind { ordinary, chess960 }

enum SideChoice {
  white,
  random,
  black;

  Side choose(math.Random random) => switch (this) {
    white => Side.white,
    black => Side.black,
    SideChoice.random => random.nextBool() ? Side.white : Side.black,
  };
}

// What the user chose the last time.

final opponentKindProvider = SettingProvider<OpponentKind>(
  () => Setting(
    PreferenceKey.playOpponent,
    choices: OpponentKind.values.asNameMap(),
    fallback: OpponentKind.maia,
  ),
);

final startKindProvider = SettingProvider<StartKind>(
  () => Setting(
    PreferenceKey.playStart,
    choices: StartKind.values.asNameMap(),
    fallback: StartKind.ordinary,
  ),
);

final maiaRatingProvider = SettingProvider<int>(
  () => Setting(
    PreferenceKey.playRating,
    choices: {
      for (var rating = Maia.ratings.min; rating <= Maia.ratings.max; rating += 100)
        '$rating': rating,
    },
    fallback: 1100,
  ),
);

final stockfishLevelProvider = SettingProvider<int>(
  () => Setting(
    PreferenceKey.playLevel,
    choices: {for (var level = 1; level <= StockfishOpponent.levels; level++) '$level': level},
    fallback: 1,
  ),
);

final sideChoiceProvider = SettingProvider<SideChoice>(
  () => Setting(
    PreferenceKey.playSide,
    choices: SideChoice.values.asNameMap(),
    fallback: SideChoice.random,
  ),
);

final timeControlProvider = SettingProvider<TimeControl?>(
  () => Setting(
    PreferenceKey.playTime,
    choices: {
      'none': null,
      for (final control in const [
        TimeControl(1, 0),
        TimeControl(3, 2),
        TimeControl(5, 0),
        TimeControl(10, 0),
        TimeControl(15, 10),
        TimeControl(30, 0),
      ])
        control.name: control,
    },
    fallback: null,
  ),
);

/// Whether the engine says something about each move of the user.
final playFeedbackProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.playFeedback,
    choices: const {'on': true, 'off': false},
    fallback: true,
  ),
);
