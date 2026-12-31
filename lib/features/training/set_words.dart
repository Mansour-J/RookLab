import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

/// The page with all sets, however they are trained.
const setsLocation = '/training/sets';

/// How the puzzles of a set come back.
enum SetMethod { spaced, woodpecker }

/// The address of the page for a new set. The [method] is chosen there already.
String newSetLocation([SetMethod? method]) =>
    '$setsLocation/new${method == null ? '' : '?method=${method.name}'}';

/// The most important thing to know about all sets, and whether something is waiting. Null without any.
({String text, bool isWaiting})? setsStatusOf(
  AppLocalizations l10n,
  DateTime today, {
  required List<SpacedSet> spaced,
  required List<WoodpeckerSet> woodpecker,
}) {
  if (spaced.isEmpty && woodpecker.isEmpty) return null;
  final due = spaced.fold(0, (sum, set) => sum + set.dueOn(today).length);
  final fresh = spaced.fold(0, (sum, set) => sum + set.newOn(today).length);
  final cycles = woodpecker.where((set) => set.isWaiting(today)).toList();
  final toDo = toDoInWords(l10n, due: due, fresh: fresh);
  if (toDo != null || cycles.isNotEmpty) {
    final text = switch ((toDo, cycles)) {
      (final toDo?, []) => toDo,
      (final toDo?, _) => '$toDo, ${l10n.planCycles(cycles.length)}',
      (_, [final set]) => switch (set.open) {
        final open? => l10n.setInCycle(set.name, open.number, open.done, set.size),
        null => l10n.setIsReady(set.name, set.currentNumber),
      },
      _ => l10n.setsWaiting(cycles.length),
    };
    return (text: text, isWaiting: true);
  }

  // Then what comes next, whichever is first.
  final next = [
    if (comingBack(spaced, today) case final next?)
      (
        days: daysBetween(today, next.day),
        text: l10n.comesBackCount(next.count, whenInWords(l10n, daysBetween(today, next.day))),
      ),
    for (final set in woodpecker)
      if (set.stageOn(today) == SetStage.resting)
        (days: set.daysUntilNext(today), text: '${set.name}: ${set.status(l10n, today)}'),
  ];
  if (next.isEmpty) {
    return (text: spaced.isEmpty ? l10n.allSetsDone : l10n.nothingComesBack, isWaiting: false);
  }
  return (text: next.reduce((a, b) => b.days < a.days ? b : a).text, isWaiting: false);
}
