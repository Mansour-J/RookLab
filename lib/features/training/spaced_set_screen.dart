import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/folding_line.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/training/puzzles_on_paper.dart';
import 'package:rooklab/features/training/reviewed_puzzles.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/features/training/set_words.dart';
import 'package:rooklab/features/training/spaced_charts.dart';
import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/sheets/open_sheet.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/spaced_statistics.dart';
import 'package:rooklab/training/training.dart';

/// A set of puzzles: what to do today, and whether it works.
class SpacedSetScreen extends ConsumerStatefulWidget {
  const SpacedSetScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<SpacedSetScreen> createState() => _SpacedSetScreenState();
}

class _SpacedSetScreenState extends ConsumerState<SpacedSetScreen> {
  /// The puzzles to look at again, once one of them is open. They stay the same until it is closed.
  List<ReviewedPuzzle> _reviewed = const [];
  int? _open;

  void _review(int? index) => setState(() => _open = index);

  void _delete(SpacedSet set) {
    final l10n = AppLocalizations.of(context);
    final restore = ref.read(spacedProvider.notifier).delete(set.id);
    showWithUndo(context, l10n.setDeleted, label: l10n.undo, onUndo: restore);
    context.go(setsLocation);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final set = ref.watch(spacedSetProvider(widget.id));
    if (set == null) return const SetGone();
    if (_open case final index?) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _review(null);
        },
        child: PuzzleReview(
          _reviewed,
          index: index,
          closeLabel: l10n.backToSet,
          onSelected: _review,
        ),
      );
    }

    final today = ref.watch(trainingProvider.select((state) => state.today));
    final statistics = SpacedStatistics(set, today: today);
    final hasBegun = statistics.byDay.isNotEmpty;
    final slipping = statistics.slipping.where((it) => !it.isLeftOut).toList();
    final faint = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    void open(List<ReviewedPuzzle> puzzles, int index) {
      _reviewed = puzzles;
      _review(index);
    }

    return TrainingPage(
      title: set.name,
      width: PageWidth.full,
      onBack: () => context.go(setsLocation),
      backLabel: l10n.backToSets,
      actions: [
        MoreMenu([
          (
            icon: Icons.tune,
            label: l10n.setOptions,
            onPressed: () => context.go('${spacedSetLocation(set.id)}/options'),
          ),
          (
            icon: Icons.print_outlined,
            label: l10n.sheetMake,
            onPressed: () => ref.read(openSheetProvider)([
              for (final SpacedPuzzle(:puzzle) in set.puzzles) puzzle.start().onPaper(),
            ], title: set.name),
          ),
          (icon: Icons.delete_outline, label: l10n.deleteSet, onPressed: () => _delete(set)),
        ]),
      ],
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          TwoColumns(
            minWidth: setColumnWidth,
            between: 16,
            left: [
              _Today(set, today),
              if (slipping.isNotEmpty)
                LookAgain(
                  title: l10n.keepSlipping(slipping.length),
                  count: slipping.length,
                  onLook: () => open(_reviewedOf(slipping, l10n), 0),
                  listLabel: l10n.leaveOutOrBegin(slipping.length),
                  list: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(l10n.aboutSlippingPuzzles(set.plan.slips), style: faint),
                      _Puzzles(set.id, slipping, onOpen: open),
                    ],
                  ),
                ),
            ],
            right: [
              SetPart(l10n.stagesTitle, isFirst: true, child: StageStatistics(set)),
              if (hasBegun)
                SetPart(
                  l10n.weekTitle,
                  child: Padding(padding: const EdgeInsets.all(16), child: WeekAhead(statistics)),
                ),
            ],
            last: [
              if (hasBegun) ...[
                const SizedBox(height: 12),
                FoldingLines([
                  (
                    label: l10n.recallTitle,
                    value: RecallStatistics.inShort(l10n, statistics, aim: set.plan.recall),
                    builder: (_) => RecallStatistics(statistics, aim: set.plan.recall),
                  ),
                  // About a single theme, that would say the same again.
                  if (set.themes.length != 1 && statistics.byTheme.isNotEmpty)
                    (
                      label: l10n.byThemeOfSet,
                      value: ThemeStatistics.inShort(l10n, statistics.byTheme),
                      builder: (_) => ThemeStatistics(statistics.byTheme),
                    ),
                  (
                    label: l10n.calendarTitle,
                    value: l10n.trainedDays(statistics.byDay.length),
                    builder: (_) => SpacedCalendar(statistics, today: today),
                  ),
                  if (set.leftOut.isNotEmpty)
                    (
                      label: l10n.leftOutTitle,
                      value: l10n.puzzlesInSet(set.leftOut.length),
                      builder: (_) => _Puzzles(set.id, set.leftOut, onOpen: open),
                    ),
                ]),
              ],
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 0),
                child: Text(set.contents(l10n), style: faint),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// The [puzzles] as something to look at again, and why.
List<ReviewedPuzzle> _reviewedOf(List<SpacedPuzzle> puzzles, AppLocalizations l10n) => [
  for (final puzzle in puzzles)
    (
      puzzle: puzzle.puzzle,
      reason: puzzle.slips == 0 ? l10n.leftOut : l10n.forgottenTimes(puzzle.slips),
      isSolved: puzzle.last?.event.isSolved ?? false,
    ),
];

/// What there is to do today, and the button that leads to it.
class _Today extends StatelessWidget {
  const _Today(this.set, this.today);

  final SpacedSet set;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final faint = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final due = set.dueOn(today).length;
    final fresh = set.newOn(today).length;
    final waiting = set.ready.length - fresh;
    final toDo = toDoInWords(l10n, due: due, fresh: fresh);
    // Whoever has done enough can go on all the same, but is not asked to.
    final more = math.min(waiting > 0 ? waiting : set.fresh.length, set.plan.inOneGo);
    final location = spacedSetLocation(set.id);
    final texts = [
      if (toDo != null) ...[
        if (due + fresh > set.plan.inOneGo) l10n.atATime(set.plan.inOneGo),
        [l10n.thenEnough, if (waiting > 0) l10n.moreNewWait(waiting)].join(' '),
      ] else ...[
        if (set.nextAfter(today) case (:final day, :final count))
          '${l10n.comesBackCount(count, whenInWords(l10n, daysBetween(today, day)))}.',
        if (waiting > 0)
          l10n.moreNewWait(waiting)
        else if (set.fresh.isNotEmpty)
          l10n.learningNow(set.stages[SpacedStage.learning]!)
        else
          l10n.allBegun,
      ],
    ];
    return NextStepCard(
      title: toDo ?? (waiting > 0 ? l10n.enoughForToday : l10n.dueCount(0)),
      button: toDo != null
          ? FilledButton.icon(
              onPressed: () => context.go('$location/train'),
              icon: const Icon(Icons.play_arrow),
              label: Text(l10n.startTraining),
            )
          : more > 0
          ? OutlinedButton(
              onPressed: () => context.go('$location/more'),
              child: Text(l10n.learnNew(more)),
            )
          : null,
      children: [
        for (final text in texts)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(text, style: faint),
          ),
      ],
    );
  }
}

/// Puzzles that need a decision: to look at them, to leave them out, to take them in, or to begin anew.
class _Puzzles extends ConsumerWidget {
  const _Puzzles(this.setId, this.puzzles, {required this.onOpen});

  final String setId;
  final List<SpacedPuzzle> puzzles;
  final void Function(List<ReviewedPuzzle> puzzles, int index) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final reviewed = _reviewedOf(puzzles, l10n);
    void note(SpacedPuzzle puzzle, SpacedEvent event, String message) {
      final undo = ref.read(spacedProvider.notifier).note(setId, puzzle.puzzle, event);
      showWithUndo(context, message, label: l10n.undo, onUndo: undo);
    }

    return Column(
      children: [
        for (final (index, puzzle) in puzzles.indexed)
          ReviewedPuzzleRow(
            reviewed[index],
            onTap: () => onOpen(reviewed, index),
            menu: MoreMenu([
              puzzle.isLeftOut
                  ? (
                      icon: Icons.add_circle_outline,
                      label: l10n.takeIn,
                      onPressed: () => note(puzzle, SpacedEvent.resumed, l10n.isTakenIn),
                    )
                  : (
                      icon: Icons.remove_circle_outline,
                      label: l10n.leaveOut,
                      onPressed: () => note(puzzle, SpacedEvent.paused, l10n.isLeftOut),
                    ),
              (
                icon: Icons.restart_alt,
                label: l10n.beginAgain,
                onPressed: () => note(puzzle, SpacedEvent.restarted, l10n.isBegunAgain),
              ),
            ]),
          ),
      ],
    );
  }
}
