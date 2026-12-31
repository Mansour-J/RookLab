import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';

const spacedLocation = '/training/spaced';

/// The address of a set.
String spacedSetLocation(String id) => '$spacedLocation/$id';

/// After so many [days], as somebody would say it.
String whenInWords(AppLocalizations l10n, int days) => switch (days) {
  < 21 => l10n.inDays(days),
  < 63 => l10n.inWeeks((days / 7).round()),
  < 700 => l10n.inMonths((days / 30.4).round()),
  _ => l10n.inYears((days / 365).round()),
};

/// What there is to do with some sets, and whether something is waiting.
typedef SpacedStatus = ({String text, bool isWaiting});

extension SpacedSetWords on SpacedSet {
  /// What it is made of, with no more than the first [most] themes.
  String contents(AppLocalizations l10n, {int most = 2}) => [
    themes.inWords(l10n, most: most),
    l10n.puzzlesInSet(size),
    l10n.ratedBetween(lowest, highest),
  ].join(' · ');

  SpacedStatus status(AppLocalizations l10n, DateTime today) => _statusOf([this], l10n, today);
}

/// The most important thing to know about all [sets]. Null without any.
SpacedStatus? spacedStatusOf(List<SpacedSet> sets, AppLocalizations l10n, DateTime today) =>
    sets.isEmpty ? null : _statusOf(sets, l10n, today);

SpacedStatus _statusOf(List<SpacedSet> sets, AppLocalizations l10n, DateTime today) {
  final due = sets.fold(0, (sum, set) => sum + set.dueOn(today).length);
  if (due > 0) return (text: l10n.dueCount(due), isWaiting: true);
  final ready = sets.fold(0, (sum, set) => sum + set.ready.length);
  if (ready > 0) return (text: l10n.newToLearn(ready), isWaiting: true);
  final next = [for (final set in sets) ?set.nextAfter(today)]
    ..sort((a, b) => a.day.compareTo(b.day));
  if (next.isEmpty) return (text: l10n.nothingComesBack, isWaiting: false);
  final day = next.first.day;
  final count = next.where((it) => it.day == day).fold(0, (sum, it) => sum + it.count);
  return (
    text: l10n.comesBackCount(count, whenInWords(l10n, daysBetween(today, day))),
    isWaiting: false,
  );
}
