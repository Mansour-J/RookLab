import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

const setsLocation = '/training/woodpecker';

/// The address of a set.
String setLocation(String id) => '$setsLocation/$id';

extension DurationWords on Duration {
  /// The same for a time that somebody has chosen, which has no tenths of a second.
  String inWholeWords(AppLocalizations l10n) =>
      inSeconds % 60 == 0 ? l10n.minutesOnly(inMinutes) : l10n.wholeTime(inMinutes, inSeconds % 60);

  /// As exact as somebody wants to know it: tenths of a second only for something fast. Like a clock, it counts the
  /// seconds that are over.
  String inWords(AppLocalizations l10n) {
    final seconds = inSeconds;
    if (seconds < 10) return l10n.seconds((inMilliseconds ~/ 100 / 10).toStringAsFixed(1));
    if (seconds < 60) return l10n.seconds('$seconds');
    if (seconds < 600) return l10n.minutesAndSeconds(seconds ~/ 60, seconds % 60);
    final minutes = (seconds / 60).round();
    return minutes < 60
        ? l10n.minutesOnly(minutes)
        : l10n.hoursAndMinutes(minutes ~/ 60, minutes % 60);
  }

  /// The way a clock shows it.
  String get asClock => '$inMinutes:${'${inSeconds % 60}'.padLeft(2, '0')}';

  /// For where there is little room, which screen readers do not need: the words, unless a clock says it shorter.
  String inShort(AppLocalizations l10n) => inMinutes == 0 ? inWords(l10n) : asClock;
}

extension WoodpeckerSetWords on WoodpeckerSet {
  /// What it is made of, with no more than the first [most] themes.
  String contents(AppLocalizations l10n, {int most = 2}) => [
    themes.inWords(l10n, most: most),
    l10n.puzzlesInSet(size),
    l10n.ratedBetween(lowest, highest),
  ].join(' · ');

  /// How many days there are from [today] until the next cycle begins.
  int daysUntilNext(DateTime today) => daysBetween(today, nextOn!);

  /// What there is to do with it.
  String status(AppLocalizations l10n, DateTime today) => switch (stageOn(today)) {
    SetStage.fresh || SetStage.ready => l10n.setIsReadyHere(currentNumber),
    SetStage.open => '${l10n.cycleNumber(currentNumber)}: ${l10n.puzzlesDoneOf(open!.done, size)}',
    SetStage.resting => l10n.setRests(daysUntilNext(today), currentNumber),
    SetStage.through => l10n.allCyclesDone(finished.length),
  };

  /// How long the rest of the open cycle took in the one before. Null if nobody can say.
  String? timeOfRest(AppLocalizations l10n, SetHistory history) {
    final number = currentNumber;
    final left = history.left(number, order: plan.order, id: id);
    final time = history.timeBefore(number, left);
    return time == null || left.isEmpty
        ? null
        : l10n.restTookBefore(left.length, time.inWords(l10n), number - 1);
  }

  /// Whether it is waiting for the user.
  bool isWaiting(DateTime today) => switch (stageOn(today)) {
    SetStage.fresh || SetStage.open || SetStage.ready => true,
    SetStage.resting || SetStage.through => false,
  };
}

/// The most important thing to know about all sets, and whether one is waiting. Null without any.
({String text, bool isWaiting})? statusOf(
  List<WoodpeckerSet> sets,
  AppLocalizations l10n,
  TrainingState training,
) {
  final today = training.today;
  final waiting = sets.where((set) => set.isWaiting(today)).toList();
  final resting = sets.where((set) => set.stageOn(today) == SetStage.resting).toList()
    ..sort((a, b) => a.nextOn!.compareTo(b.nextOn!));
  return switch ((waiting, resting)) {
    _ when sets.isEmpty => null,
    ([final set], _) => (
      text: switch (set.open) {
        final open? => l10n.setInCycle(set.name, open.number, open.done, set.size),
        null => l10n.setIsReady(set.name, set.currentNumber),
      },
      isWaiting: true,
    ),
    ([_, ...], _) => (text: l10n.setsWaiting(waiting.length), isWaiting: true),
    (_, [final next, ...]) => (text: '${next.name}: ${next.status(l10n, today)}', isWaiting: false),
    _ => (text: l10n.allSetsDone, isWaiting: false),
  };
}
