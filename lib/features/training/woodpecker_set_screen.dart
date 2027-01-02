import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/folding_line.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/training/cycle_statistics.dart';
import 'package:rooklab/features/training/puzzles_on_paper.dart';
import 'package:rooklab/features/training/reviewed_puzzles.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/features/training/set_words.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/sheets/open_sheet.dart';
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

  /// With fewer puzzles about a theme, one of them alone would decide.
  static const _enoughOfTheme = 3;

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
    final stubborn = last == null
        ? const <ReviewedPuzzle>[]
        : _reviewedOf(history.stubborn(average: last.average), l10n);
    final byTheme = [
      if (last != null)
        for (final result in history.byTheme(last.number))
          if (result.count >= _enoughOfTheme) result,
    ];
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
            onPressed: () => context.go('${setLocation(set.id)}/options'),
          ),
          if (set.open != null)
            (
              icon: Icons.skip_next,
              label: l10n.endCycle,
              onPressed: () => unawaited(_endCycle(set)),
            ),
          (
            icon: Icons.print_outlined,
            label: l10n.sheetMake,
            onPressed: () => ref.read(openSheetProvider)([
              for (final puzzle in history.puzzles) puzzle.start().onPaper(),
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
              _NextStep(set, history),
              if (stubborn.isNotEmpty)
                LookAgain(
                  title: l10n.notBetterYet(stubborn.length),
                  count: stubborn.length,
                  onLook: () => open(stubborn, 0),
                  listLabel: l10n.showThem,
                  list: _Stubborn(stubborn, onSelected: (index) => open(stubborn, index)),
                ),
            ],
            right: [
              SetPart(
                l10n.stagesTitle,
                isFirst: true,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      CycleSteps(set),
                      // The circles say that to screen readers.
                      ExcludeSemantics(
                        child: Text(l10n.cyclesDoneOf(set.finished.length, set.plan.cycles)),
                      ),
                      if (set.finished.length == 1) Text(l10n.chartsLater, style: faint),
                    ],
                  ),
                ),
              ),
              if (set.finished.length > 1)
                SetPart(
                  l10n.timeByCycle,
                  child: Padding(padding: const EdgeInsets.all(16), child: TimeByCycle(set)),
                ),
            ],
            last: [
              if (set.cycles.lastOrNull case final current?) ...[
                const SizedBox(height: 12),
                FoldingLines([
                  (
                    label: l10n.cycleNumber(current.number),
                    value: [
                      l10n.percent((current.accuracy * 100).round()),
                      current.average.inWords(l10n),
                    ].join(' · '),
                    builder: (_) =>
                        CycleNumbers(current, first: set.cycles.first, history: history),
                  ),
                  if (last != null && set.finished.length > 1)
                    (
                      label: l10n.solvedByCycle,
                      value: l10n.percent((last.accuracy * 100).round()),
                      builder: (_) => SolvedByCycle(set.finished),
                    ),
                  // About a single theme, that would say the same again.
                  if (last != null && byTheme.isNotEmpty && set.themes.length != 1)
                    (
                      label: l10n.byThemeInCycle(last.number),
                      value: ThemeStatistics.inShort(l10n, byTheme),
                      builder: (_) => ThemeStatistics(byTheme),
                    ),
                  (
                    label: l10n.allCycles,
                    value: '${set.cycles.length}',
                    builder: (_) => CycleList(set),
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

  /// The [puzzles] as something to look at again, and why.
  static List<ReviewedPuzzle> _reviewedOf(List<PuzzleHistory> puzzles, AppLocalizations l10n) => [
    for (final PuzzleHistory(:puzzle, :attempts) in puzzles)
      (
        puzzle: puzzle,
        reason: attempts.last.isSolved
            ? l10n.noFaster(attempts.last.time.inWords(l10n), attempts.first.time.inWords(l10n))
            : l10n.missedTimes(attempts.where((it) => !it.isSolved).length, attempts.length),
        isSolved: attempts.last.isSolved,
      ),
  ];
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
      SetStage.open => set.timeOfRest(l10n, history),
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
    return NextStepCard(
      title: switch (stage) {
        SetStage.resting => l10n.cycleDone(last!.number),
        SetStage.through => l10n.allCyclesDone(set.finished.length),
        _ when number > set.plan.cycles => l10n.cycleNumber(number),
        _ => l10n.cycleOf(number, set.plan.cycles),
      },
      // Whoever should rest can go on all the same, but is not asked to.
      button: stage == SetStage.resting || stage == SetStage.through
          ? OutlinedButton(onPressed: start, child: Text(label))
          : FilledButton.icon(
              onPressed: start,
              icon: const Icon(Icons.play_arrow),
              label: Text(label),
            ),
      children: [
        if (open != null) ...[
          const SizedBox(height: 12),
          CycleBar(open, size: set.size),
          const SizedBox(height: 6),
          Text(l10n.puzzlesDoneOf(open.done, set.size), style: theme.textTheme.labelLarge),
        ],
        if (text != null) ...[
          const SizedBox(height: 4),
          Text(
            text,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ],
      ],
    );
  }
}

/// The puzzles that do not get better, one by one.
class _Stubborn extends StatefulWidget {
  const _Stubborn(this.puzzles, {required this.onSelected});

  final List<ReviewedPuzzle> puzzles;
  final ValueChanged<int> onSelected;

  @override
  State<_Stubborn> createState() => _StubbornState();
}

class _StubbornState extends State<_Stubborn> {
  bool _showsAll = false;

  /// More than this is no help to begin with.
  static const _few = 5;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final puzzles = widget.puzzles;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.aboutStubborn,
          style: Theme.of(context).textTheme.bodyMedium
              ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 4),
        for (final (index, puzzle) in puzzles.indexed)
          if (_showsAll || index < _few)
            ReviewedPuzzleRow(puzzle, onTap: () => widget.onSelected(index)),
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
