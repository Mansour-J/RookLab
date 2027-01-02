import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/woodpecker_icon.dart';
import 'package:rooklab/features/training/start_card.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/due.dart';

/// Says how much there is to repeat today and what could follow, and starts with it. The mistakes from the games of the
/// user are not in it, because those are repeated on the page about them.
class TodayCard extends ConsumerWidget {
  const TodayCard({super.key});

  /// What all that is [due] consists of.
  static String _kindsOf(List<Due> due, AppLocalizations l10n) => [
    for (final (count, inWords) in [
      (due.whereType<DueOpening>().length, l10n.dueOpenings),
      (due.whereType<DuePosition>().length, l10n.duePositions),
      (due.whereType<DueStudy>().length, l10n.dueStudies),
      (due.whereType<DueTrap>().length, l10n.dueTraps),
      (due.whereType<DuePuzzle>().length, l10n.duePuzzles),
    ])
      if (count > 0) inWords(count),
  ].join(', ');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final due = ref.watch(duePartProvider(DuePart.withoutMistakes));
    final (:fresh, :cycle) = ref.watch(waitingProvider(DuePart.withoutMistakes));
    void start() => context.go('/training/today');

    final thenCycle = cycle == null
        ? null
        : (
            icon: IconTheme(
              data: IconThemeData(size: 24, color: Accent.brick.of(context)),
              child: const WoodpeckerIcon(),
            ),
            text: l10n.thenCycle(cycle.name, cycle.currentNumber),
          );
    return switch (null) {
      _ when due.isNotEmpty => StartCard(
        picture: (size) => DueBoard(due.first, size: size),
        title: l10n.toRepeat(due.length),
        text: _kindsOf(due, l10n),
        next: fresh == null
            ? thenCycle
            : (
                icon: Icon(Icons.event_repeat, color: Accent.green.of(context)),
                text: l10n.thenNew(fresh.puzzles.length),
              ),
        onStart: start,
      ),
      _ when fresh != null => StartCard(
        picture: (size) => DueBoard(DuePuzzle(fresh.set, fresh.puzzles.first), size: size),
        title: l10n.newPuzzles(fresh.puzzles.length),
        text: l10n.newPuzzlesOf(fresh.set.name),
        next: thenCycle,
        onStart: start,
      ),
      _ when cycle != null => StartCard(
        // Its clock would not see somebody who thinks about the board here.
        picture: (_) => const AccentIcon.drawn(WoodpeckerIcon(), accent: Accent.brick, size: 64),
        title: l10n.setAndCycle(cycle.name, cycle.currentNumber),
        text: l10n.puzzlesDoneOf(cycle.open!.done, cycle.size),
        onStart: () => context.go('${setLocation(cycle.id)}/train'),
      ),
      // The row below it says so if there are mistakes to repeat.
      _ when ref.watch(duePartProvider(DuePart.mistakes)).isNotEmpty => StartCard(
        title: l10n.nothingDueInSets,
      ),
      _ => StartCard(title: l10n.dueCount(0)),
    };
  }
}
