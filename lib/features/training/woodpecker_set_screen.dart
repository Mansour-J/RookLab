import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/training/cycle_statistics.dart';
import 'package:rooklab/features/training/reviewed_puzzles.dart';
import 'package:rooklab/features/training/set_options_screen.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

/// A set of puzzles: what to do with it next, and whether it works.
class WoodpeckerSetScreen extends ConsumerStatefulWidget {
  const WoodpeckerSetScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<WoodpeckerSetScreen> createState() => _WoodpeckerSetScreenState();
}

class _WoodpeckerSetScreenState extends ConsumerState<WoodpeckerSetScreen> {
  /// The puzzles to look at again, once one of them is open. They stay the same until it is closed.
  List<ReviewedPuzzle> _reviewed = const [];
  int? _open;

  void _review(int? index) => setState(() => _open = index);

  void _delete(WoodpeckerSet set) {
    final l10n = AppLocalizations.of(context);
    final restore = ref.read(woodpeckerProvider.notifier).delete(set.id);
    showWithUndo(context, l10n.setDeleted, label: l10n.undo, onUndo: restore);
    context.go(setsLocation);
  }

  Future<void> _endCycle(WoodpeckerSet set) async {
    final l10n = AppLocalizations.of(context);
    final open = set.open!;
    final isSure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.endCycle),
        scrollable: true,
        content: Text(l10n.aboutEndCycle(set.size - open.done, open.number)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.endCycle)),
        ],
      ),
    );
    if ((isSure ?? false) && mounted) ref.read(woodpeckerProvider.notifier).endCycle(set);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final set = ref.watch(woodpeckerSetProvider(widget.id));
    void close() => context.go(setsLocation);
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

    final history = ref.watch(setHistoryProvider(widget.id));
    final last = set.finished.lastOrNull;
    return TrainingPage(
      title: set.name,
      width: PageWidth.full,
      onBack: close,
      backLabel: l10n.backToSets,
      actions: [
        MenuAnchor(
          menuChildren: [
            AsButton(
              child: MenuItemButton(
                onPressed: () => context.go('${setLocation(set.id)}/options'),
                leadingIcon: const Icon(Icons.tune),
                child: Text(l10n.setOptions),
              ),
            ),
            if (set.open != null)
              AsButton(
                child: MenuItemButton(
                  onPressed: () => unawaited(_endCycle(set)),
                  leadingIcon: const Icon(Icons.skip_next),
                  child: Text(l10n.endCycle),
                ),
              ),
            AsButton(
              child: MenuItemButton(
                onPressed: () => _delete(set),
                leadingIcon: const Icon(Icons.delete_outline),
                child: Text(l10n.deleteSet),
              ),
            ),
          ],
          builder: (context, menu, _) => IconButton(
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            tooltip: l10n.moreActions,
            icon: const Icon(Icons.more_vert),
          ),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          Text(
            set.contents(l10n),
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          TwoColumns(
            gap: 32,
            left: [
              _NextStep(set, history),
              if (set.cycles.isNotEmpty)
                CycleNumbers(set.cycles.last, first: set.cycles.first, history: history),
              if (set.finished.length > 1)
                CycleCharts(set)
              else if (last != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(l10n.chartsLater),
                ),
            ],
            right: [
              if (set.cycles.isNotEmpty) CycleList(set),
              if (last != null)
                _Stubborn(
                  history.stubborn(average: last.average),
                  onSelected: (puzzles, index) {
                    _reviewed = puzzles;
                    _review(index);
                  },
                ),
              if (last != null && set.theme == null) _Themes(history, last.number),
            ],
          ),
        ],
      ),
    );
  }
}

/// Where the user is in the plan, and the button that leads on.
class _NextStep extends ConsumerWidget {
  const _NextStep(this.set, this.history);

  final WoodpeckerSet set;
  final SetHistory history;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final today = ref.watch(trainingProvider.select((state) => state.today));
    final stage = set.stageOn(today);
    final number = set.currentNumber;
    final last = set.finished.lastOrNull;
    final open = set.open;

    final text = switch (stage) {
      SetStage.fresh => l10n.aboutFirstCycle,
      SetStage.open => _whatIsLeft(l10n, open!),
      SetStage.resting => l10n.restUntil(set.daysUntilNext(today)),
      SetStage.ready => switch (set.plan.goal) {
        final goal? => l10n.goalForCycle(
          (last!.average * (goal / 100)).inWords(l10n),
          last.number,
          last.average.inWords(l10n),
        ),
        null => l10n.nextCycleIsReady(last!.number, last.average.inWords(l10n)),
      },
      SetStage.through =>
        set.finished.length < 2
            ? null
            : l10n.fromFirstToLast(
                set.finished.first.average.inWords(l10n),
                last!.average.inWords(l10n),
                last.number,
              ),
    };
    final label = switch (stage) {
      SetStage.open => l10n.goOnWithCycle,
      SetStage.resting => l10n.startCycleNow(number),
      SetStage.through => l10n.oneMoreCycle,
      SetStage.fresh || SetStage.ready => l10n.startCycle(number),
    };
    void start() => context.go('${setLocation(set.id)}/train');
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(switch (stage) {
                SetStage.resting => l10n.cycleDone(last!.number),
                SetStage.through => l10n.allCyclesDone(set.finished.length),
                _ when number > set.plan.cycles => l10n.cycleNumber(number),
                _ => l10n.cycleOf(number, set.plan.cycles),
              }, style: theme.textTheme.titleLarge),
            ),
            const SizedBox(height: 12),
            CycleSteps(set),
            if (open != null) ...[
              const SizedBox(height: 16),
              CycleBar(open, size: set.size),
              const SizedBox(height: 6),
              Text(l10n.puzzlesDoneOf(open.done, set.size), style: theme.textTheme.labelLarge),
            ],
            if (text != null) ...[const SizedBox(height: 12), Text(text)],
            const SizedBox(height: 16),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              // Whoever should rest can go on all the same, but is not asked to.
              child: stage == SetStage.resting || stage == SetStage.through
                  ? OutlinedButton(onPressed: start, child: Text(label))
                  : FilledButton.icon(
                      onPressed: start,
                      icon: const Icon(Icons.play_arrow),
                      label: Text(label),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  /// How long the rest took in the cycle before, if there was one.
  String? _whatIsLeft(AppLocalizations l10n, Cycle open) {
    final left = history.left(open.number, order: set.plan.order, id: set.id);
    final time = history.timeBefore(open.number, left);
    return time == null || left.isEmpty
        ? null
        : l10n.restTookBefore(left.length, time.inWords(l10n), open.number - 1);
  }
}

/// The puzzles that do not get better, to look at them again.
class _Stubborn extends StatefulWidget {
  const _Stubborn(this.puzzles, {required this.onSelected});

  final List<PuzzleHistory> puzzles;
  final void Function(List<ReviewedPuzzle> puzzles, int index) onSelected;

  @override
  State<_Stubborn> createState() => _StubbornState();
}

class _StubbornState extends State<_Stubborn> {
  bool _showsAll = false;

  /// More than this is no help to begin with.
  static const _few = 5;

  String _reasonOf(PuzzleHistory history, AppLocalizations l10n) {
    final attempts = history.attempts;
    final missed = attempts.where((it) => !it.isSolved).length;
    return attempts.last.isSolved
        ? l10n.noFaster(attempts.last.time.inWords(l10n), attempts.first.time.inWords(l10n))
        : l10n.missedTimes(missed, attempts.length);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final faint = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final puzzles = [
      for (final history in widget.puzzles)
        (
          puzzle: history.puzzle,
          reason: _reasonOf(history, l10n),
          isSolved: history.attempts.last.isSolved,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatisticsTitle(l10n.stubbornTitle),
        Text(puzzles.isEmpty ? l10n.nothingStubborn : l10n.aboutStubborn, style: faint),
        const SizedBox(height: 4),
        for (final (index, puzzle) in puzzles.indexed)
          if (_showsAll || index < _few)
            ReviewedPuzzleRow(puzzle, onTap: () => widget.onSelected(puzzles, index)),
        if (!_showsAll && puzzles.length > _few)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () => setState(() => _showsAll = true),
              child: Text(l10n.showAllOf(puzzles.length)),
            ),
          ),
      ],
    );
  }
}

/// How a cycle went with each theme, the worst first.
class _Themes extends StatelessWidget {
  const _Themes(this.history, this.number);

  final SetHistory history;
  final int number;

  /// With fewer puzzles, one of them alone would decide.
  static const _enough = 3;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final themes = history.byTheme(number).where((it) => it.count >= _enough).toList();
    if (themes.isEmpty) return const SizedBox();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatisticsTitle(l10n.byThemeInCycle(number)),
        for (final (:theme, :solved, :count) in themes)
          StatisticsRow(theme.label(l10n), l10n.solvedOf(solved, count)),
      ],
    );
  }
}
