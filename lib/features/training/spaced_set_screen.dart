import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/training/reviewed_puzzles.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/features/training/spaced_charts.dart';
import 'package:rooklab/features/training/spaced_screen.dart';
import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/puzzles.dart';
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
    context.go(spacedLocation);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final set = ref.watch(spacedSetProvider(widget.id));
    if (set == null) return const SpacedSetGone();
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
    void open(List<ReviewedPuzzle> puzzles, int index) {
      _reviewed = puzzles;
      _review(index);
    }

    return TrainingPage(
      title: set.name,
      width: PageWidth.full,
      onBack: () => context.go(spacedLocation),
      backLabel: l10n.backToSets,
      actions: [
        MoreMenu([
          (
            icon: Icons.tune,
            label: l10n.setOptions,
            onPressed: () => context.go('${spacedSetLocation(set.id)}/options'),
          ),
          (icon: Icons.delete_outline, label: l10n.deleteSet, onPressed: () => _delete(set)),
        ]),
      ],
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(
            set.contents(l10n, most: PuzzleTheme.values.length),
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TwoColumns(
            gap: 32,
            left: [
              _Today(set, today),
              StageStatistics(set),
              if (hasBegun) ...[WeekAhead(statistics), SpacedCalendar(statistics, today: today)],
            ],
            right: [
              if (hasBegun) ...[
                RecallStatistics(statistics, aim: set.plan.recall),
                StatisticsTitle(l10n.slippingTitle),
                Text(
                  slipping.isEmpty
                      ? l10n.noneSlipping(set.plan.slips)
                      : l10n.aboutSlippingPuzzles(set.plan.slips),
                  style: Theme.of(context).textTheme.bodyMedium
                      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                _Puzzles(set.id, slipping, onOpen: open),
                if (set.leftOut.isNotEmpty) ...[
                  StatisticsTitle(l10n.leftOutTitle),
                  _Puzzles(set.id, set.leftOut, onOpen: open),
                ],
                // About a single theme, that would say the same again.
                if (set.themes.length != 1)
                  ThemeStatistics(statistics.byTheme, title: l10n.byThemeOfSet),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// What there is to do now, and the button that leads to it.
class _Today extends StatelessWidget {
  const _Today(this.set, this.today);

  final SpacedSet set;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final due = set.dueOn(today).length;
    final ready = set.ready.length;
    final fresh = set.fresh.length;
    final isWaiting = due + ready > 0;
    final next = set.nextAfter(today);
    final more = math.min(fresh, set.plan.inOneGo);
    final location = spacedSetLocation(set.id);
    final texts = [
      if (isWaiting) ...[
        if (due + ready > set.plan.inOneGo) l10n.atATime(set.plan.inOneGo),
      ] else ...[
        if (next case (:final day, :final count))
          '${l10n.comesBackCount(count, whenInWords(l10n, daysBetween(today, day)))}.',
        if (fresh > 0) l10n.learningNow(set.stages[SpacedStage.learning]!) else l10n.allBegun,
      ],
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                isWaiting
                    ? [
                        if (due > 0) l10n.toRepeat(due),
                        if (ready > 0) l10n.newOnes(ready),
                      ].join(', ')
                    : l10n.dueCount(0),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            for (final text in texts) ...[const SizedBox(height: 8), Text(text)],
            if (isWaiting || more > 0) ...[
              const SizedBox(height: 16),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                // Whoever learns enough can go on all the same, but is not asked to.
                child: isWaiting
                    ? FilledButton.icon(
                        onPressed: () => context.go('$location/train'),
                        icon: const Icon(Icons.play_arrow),
                        label: Text(l10n.startTraining),
                      )
                    : OutlinedButton(
                        onPressed: () => context.go('$location/more'),
                        child: Text(l10n.learnMore(more)),
                      ),
              ),
            ],
          ],
        ),
      ),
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
    final reviewed = [
      for (final puzzle in puzzles)
        (
          puzzle: puzzle.puzzle,
          reason: puzzle.slips == 0 ? l10n.leftOut : l10n.forgottenTimes(puzzle.slips),
          isSolved: puzzle.last?.event.isSolved ?? false,
        ),
    ];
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
