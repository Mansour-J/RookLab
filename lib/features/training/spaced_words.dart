import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';

/// The address of a set.
String spacedSetLocation(String id) => '/training/spaced/$id';

/// After so many [days], as somebody would say it.
String whenInWords(AppLocalizations l10n, int days) => switch (days) {
  < 21 => l10n.inDays(days),
  < 63 => l10n.inWeeks((days / 7).round()),
  < 700 => l10n.inMonths((days / 30.4).round()),
  _ => l10n.inYears((days / 365).round()),
};

/// What there is to do, such as "12 to repeat, 8 new". Null if there is nothing.
String? toDoInWords(AppLocalizations l10n, {required int due, required int fresh}) =>
    due + fresh == 0
    ? null
    : [if (due > 0) l10n.toRepeat(due), if (fresh > 0) l10n.newOnes(fresh)].join(', ');

/// The next day after [today] on which something comes back from some [sets], and how many puzzles that are.
({DateTime day, int count})? comingBack(List<SpacedSet> sets, DateTime today) {
  final next = [for (final set in sets) ?set.nextAfter(today)];
  if (next.isEmpty) return null;
  final day = next.map((it) => it.day).reduce((a, b) => b.isBefore(a) ? b : a);
  return (day: day, count: next.where((it) => it.day == day).fold(0, (sum, it) => sum + it.count));
}

extension SpacedSetWords on SpacedSet {
  /// What it is made of.
  String contents(AppLocalizations l10n) => [
    themes.inWords(l10n, most: themes.length),
    l10n.puzzlesInSet(size),
    l10n.ratedBetween(lowest, highest),
  ].join(' · ');

  /// What there is to do with it.
  String status(AppLocalizations l10n, DateTime today) =>
      switch (toDoInWords(l10n, due: dueOn(today).length, fresh: newOn(today).length)) {
        _ when !isBegun => l10n.setNotBegun,
        final toDo? => toDo,
        // There are new ones, but they do not belong to today.
        null when ready.isNotEmpty => l10n.enoughForToday,
        null => switch (nextAfter(today)) {
          (:final day, :final count) => l10n.comesBackCount(
            count,
            whenInWords(l10n, daysBetween(today, day)),
          ),
          null => l10n.nothingComesBack,
        },
      };
}
