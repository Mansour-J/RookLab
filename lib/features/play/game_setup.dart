import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/maia/maia.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// Who moves the pieces of one side.
sealed class Player {
  const Player();
}

/// Somebody who uses this device.
final class Person extends Player {
  const Person([this.name]);

  /// What one of two people is called. Null for whoever has not said, and for the user against the
  /// computer, who needs no name.
  final String? name;
}

/// The computer, in one of the ways that it can play.
sealed class Opponent extends Player {
  const Opponent();

  /// As it is called in the game. Names are the same in every language.
  String get name;

  /// What it needs that is not part of the app.
  Download? get download;
}

/// Plays like people with a [rating] on Lichess do.
final class MaiaOpponent extends Opponent {
  const MaiaOpponent(this.rating);

  final int rating;

  @override
  String get name => 'Maia $rating';

  @override
  Download get download => Download.maia;
}

/// Has its own way to play, and is about as strong as Maia with the same [rating].
final class CharacterOpponent extends Opponent {
  const CharacterOpponent(this.character, this.rating);

  final Character character;
  final int rating;

  @override
  String get name => '${character.title} $rating';

  /// It chooses from what Maia expects of people.
  @override
  Download get download => Download.maia;
}

/// A chess program of the past.
final class ClassicOpponent extends Opponent {
  const ClassicOpponent(this.classic, this.level);

  final Classic classic;

  /// From 1 to [Classic.levels].
  final int level;

  @override
  String get name => '${classic.title} level $level';

  @override
  Download? get download => null;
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

  @override
  Download get download => Download.stockfish;
}

/// How much time each side has.
final class TimeControl {
  const TimeControl(this.minutes, this.increment);

  /// Understands a [name]. Throws a [FormatException] for anything else, and for more than can be chosen.
  factory TimeControl.parse(String name) {
    if (RegExp(r'^(\d{1,3})\+(\d{1,2})$').firstMatch(name) case final match?) {
      final (minutes, increment) = (int.parse(match[1]!), int.parse(match[2]!));
      if (minutes >= leastMinutes && minutes <= mostMinutes && increment <= mostIncrement) {
        return TimeControl(minutes, increment);
      }
    }
    throw FormatException('Not a clock', name);
  }

  static const leastMinutes = 1;
  static const mostMinutes = 180;
  static const mostIncrement = 60;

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
  /// The user, who has the [side], against the [opponent].
  const GameSetup({
    required Opponent opponent,
    required Side side,
    required this.timeControl,
    this.hasHelp = true,
  }) : white = side == Side.white ? const Person() : opponent,
       black = side == Side.white ? opponent : const Person();

  const GameSetup.between({
    required this.white,
    required this.black,
    required this.timeControl,
    this.hasHelp = true,
  });

  final Player white;
  final Player black;

  /// Null for a game without a clock.
  final TimeControl? timeControl;

  /// Whether there are hints and comments, and whether moves can be taken back.
  final bool hasHelp;

  Player playerOf(Side side) => side == Side.white ? white : black;

  /// The side of the user. Null unless they play against the computer.
  Side? get side => switch ((white, black)) {
    (Person(), Opponent()) => Side.white,
    (Opponent(), Person()) => Side.black,
    _ => null,
  };

  /// The side below the board: that of the user, if there is one.
  Side get below => side ?? Side.white;

  /// Who the user plays against, if that is the computer.
  Opponent? get opponent => switch ((white, black)) {
    (Person(), final Opponent opponent) || (final Opponent opponent, Person()) => opponent,
    _ => null,
  };

  /// What the players need that is not part of the app.
  Set<Download> get downloads => {
    for (final player in [white, black])
      if (player case Opponent(:final download?)) download,
  };

  /// The same with the sides changed.
  GameSetup get rematch =>
      GameSetup.between(white: black, black: white, timeControl: timeControl, hasHelp: hasHelp);
}

enum OpponentKind { maia, bots, stockfish }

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

final startKindProvider = SettingProvider<StartKind>(
  () => Setting(
    PreferenceKey.playStart,
    choices: StartKind.values.asNameMap(),
    fallback: StartKind.ordinary,
  ),
);

/// What leads to an opponent: which kind it is, and how strong one of each kind should be.
final class OpponentChoices {
  OpponentChoices({
    required PreferenceKey kind,
    required PreferenceKey maiaRating,
    required PreferenceKey stockfishLevel,
    required PreferenceKey bot,
    required PreferenceKey characterRating,
    required PreferenceKey classicLevel,
    OpponentKind usualKind = OpponentKind.maia,
  }) : kind = SettingProvider(
         () => Setting(kind, choices: OpponentKind.values.asNameMap(), fallback: usualKind),
       ),
       maiaRating = SettingProvider(
         () => Setting(
           maiaRating,
           choices: _numbers(Maia.ratings.min, Maia.ratings.max, step: 100),
           fallback: 1100,
         ),
       ),
       stockfishLevel = SettingProvider(
         () => Setting(stockfishLevel, choices: _numbers(1, StockfishOpponent.levels), fallback: 1),
       ),
       bot = SettingProvider(
         () => Setting(
           bot,
           choices: {...Character.values.asNameMap(), ...Classic.values.asNameMap()},
           fallback: Character.comet,
         ),
       ),
       characterRating = SettingProvider(
         () => Setting(
           characterRating,
           choices: _numbers(Character.ratings.min, Character.ratings.max, step: 100),
           fallback: 1100,
         ),
       ),
       classicLevel = SettingProvider(
         () => Setting(
           classicLevel,
           choices: _numbers(1, Classic.values.map((it) => it.levels).reduce(math.max)),
           fallback: 1,
         ),
       );

  final SettingProvider<OpponentKind> kind;
  final SettingProvider<int> maiaRating;
  final SettingProvider<int> stockfishLevel;
  final SettingProvider<Bot> bot;
  final SettingProvider<int> characterRating;

  /// Not every program has as many levels as this can be.
  final SettingProvider<int> classicLevel;

  /// The opponent that all these choices lead to.
  late final opponent = Provider<Opponent>(
    (ref) => switch (ref.watch(kind)) {
      OpponentKind.maia => MaiaOpponent(ref.watch(maiaRating)),
      OpponentKind.stockfish => StockfishOpponent(ref.watch(stockfishLevel)),
      OpponentKind.bots => switch (ref.watch(bot)) {
        final Character character => CharacterOpponent(character, ref.watch(characterRating)),
        final Classic classic => ClassicOpponent(
          classic,
          math.min(ref.watch(classicLevel), classic.levels),
        ),
      },
    },
  );

  static Map<String, int> _numbers(int least, int most, {int step = 1}) => {
    for (var number = least; number <= most; number += step) '$number': number,
  };
}

final opponentChoices = OpponentChoices(
  kind: PreferenceKey.playOpponent,
  maiaRating: PreferenceKey.playRating,
  stockfishLevel: PreferenceKey.playLevel,
  bot: PreferenceKey.playBot,
  characterRating: PreferenceKey.playBotRating,
  classicLevel: PreferenceKey.playBotLevel,
);

/// Who the user wants to play against.
final chosenOpponentProvider = opponentChoices.opponent;

final sideChoiceProvider = SettingProvider<SideChoice>(
  () => Setting(
    PreferenceKey.playSide,
    choices: SideChoice.values.asNameMap(),
    fallback: SideChoice.random,
  ),
);

final timeControlProvider = SettingProvider<TimeControl?>(
  () => Setting.free(
    PreferenceKey.playTime,
    read: (name) => name == 'none' ? null : TimeControl.parse(name),
    write: (control) => control?.name ?? 'none',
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
