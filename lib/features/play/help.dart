import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/pairing.dart';
import 'package:rooklab/insights/explanation.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

SettingProvider<bool> _switch(PreferenceKey key, {bool fallback = false}) => SettingProvider<bool>(
  () => Setting(key, choices: const {'on': true, 'off': false}, fallback: fallback),
);

/// Whether the game stops when the user blunders or misses a win, so that they can think again.
final pauseAtBlundersProvider = _switch(PreferenceKey.playPauseAtBlunders, fallback: true);

/// Whether it stops at mistakes too. Only matters if it stops at blunders.
final pauseAtMistakesProvider = _switch(PreferenceKey.playPauseAtMistakes);

/// Whether the app says what each move does, and what is wrong with a bad one of the user.
final explainMovesProvider = _switch(PreferenceKey.playExplainMoves);

/// Whether it says how good the moves of the opponent are.
final judgeOpponentProvider = _switch(PreferenceKey.playJudgeOpponent);

final playEvaluationBarProvider = _switch(PreferenceKey.playEvaluationBar);

/// Whether there is a number as well. Only matters if there is a bar.
final playEvaluationNumberProvider = _switch(PreferenceKey.playEvaluationNumber);

/// Whether there is a bar while two bots play. That says nothing about the games of the user.
final matchBarProvider = _switch(PreferenceKey.playMatchBar);

/// Whether the user wants the next game to be one without any help.
final withoutHelpProvider = _switch(PreferenceKey.playWithoutHelp);

/// What the engine does for the user during a game without being asked.
final class Help {
  const Help({
    this.comments = false,
    this.pausesAtBlunders = false,
    this.pausesAtMistakes = false,
    this.explains = false,
    this.judgesOpponent = false,
    this.hasBar = false,
    this.hasNumber = false,
    this.hasMatchBar = false,
  });

  static const none = Help();

  final bool comments;
  final bool pausesAtBlunders;
  final bool pausesAtMistakes;
  final bool explains;
  final bool judgesOpponent;
  final bool hasBar;
  final bool hasNumber;
  final bool hasMatchBar;

  /// Whether a game should not begin without the engine. For the pause, which nobody has asked for, it would
  /// be too much to ask for a download.
  bool get needsEngine =>
      comments || (pausesAtBlunders && pausesAtMistakes) || explains || judgesOpponent || hasBar;

  /// What is left of it in a game with this [setup]. Two people get none, and two bots need none, but whoever
  /// watches them may want to see who is better.
  Help within(GameSetup setup) => switch (setup.pairing) {
    Pairing.computer when setup.hasHelp => this,
    Pairing.bots when hasMatchBar => const Help(hasBar: true),
    _ => none,
  };

  /// Whether the game stops after this move.
  bool pausesAt(ReviewedMove move) =>
      pausesAtBlunders &&
      (move.costsMuch || pausesAtMistakes && move.judgement == Judgement.mistake);
}

extension CostsMuch on ReviewedMove {
  /// Whether it is a blunder, or a mistake that lets a win go. Whoever is still winning after it does not have
  /// to find the shortest way.
  bool get costsMuch =>
      judgement == Judgement.blunder ||
      judgement == Judgement.mistake &&
          Standing.of(before.score, node.side) == Standing.winning &&
          Standing.of(after.score, node.side) != Standing.winning;
}

/// What the user has chosen. See [Help.within] for what that means in a game.
final helpProvider = Provider<Help>(
  (ref) => Help(
    comments: ref.watch(playFeedbackProvider),
    pausesAtBlunders: ref.watch(pauseAtBlundersProvider),
    pausesAtMistakes: ref.watch(pauseAtMistakesProvider),
    explains: ref.watch(explainMovesProvider),
    judgesOpponent: ref.watch(judgeOpponentProvider),
    hasBar: ref.watch(playEvaluationBarProvider),
    hasNumber: ref.watch(playEvaluationNumberProvider),
    hasMatchBar: ref.watch(matchBarProvider),
  ),
);
