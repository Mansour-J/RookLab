import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/features/training/spaced_exercise.dart';
import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';

/// Goes through what is due in a set, and then through some new puzzles. It has an end, and says how it went.
class SpacedTrainScreen extends ConsumerStatefulWidget {
  const SpacedTrainScreen(this.id, {super.key, this.wantsMore = false});

  /// That of the set.
  final String id;

  /// Whether the user wants new puzzles, although they are learning enough.
  final bool wantsMore;

  @override
  ConsumerState<SpacedTrainScreen> createState() => _SpacedTrainScreenState();
}

class _SpacedTrainScreenState extends ConsumerState<SpacedTrainScreen> {
  /// What is left, with the current puzzle at the front. What was missed comes once more at the end.
  late List<({SpacedPuzzle puzzle, bool isOnceMore})> _left;

  /// How many there are, without those that come once more.
  late int _count;

  /// How it went with those that are done, also with those that came once more.
  late List<bool> _answers;

  /// How many are done, also those that came once more.
  int _done = 0;

  /// How the puzzles are now that were done, by their names.
  late Map<String, SpacedPuzzle> _results;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  void _begin() {
    final set = ref.read(spacedSetProvider(widget.id));
    _left = [
      for (final puzzle in set == null ? const <SpacedPuzzle>[] : _trainingOf(set))
        (puzzle: puzzle, isOnceMore: false),
    ];
    _count = _left.length;
    _answers = [];
    _done = 0;
    _results = {};
  }

  List<SpacedPuzzle> _trainingOf(SpacedSet set) =>
      set.trainingOn(dayOf(ref.read(clockProvider)()), more: widget.wantsMore);

  void _finish(SpacedPuzzle after, {required bool isKnown}) {
    _answers.add(isKnown);
    _remember(after);
  }

  /// After the answer, and again if the user leaves it out then. In that case, it does not come once more.
  void _remember(SpacedPuzzle after) => setState(() {
    final id = after.puzzle.id;
    final current = _left.first;
    _results[id] = after;
    _left = [
      current,
      for (final it in _left.skip(1))
        if (it.puzzle.puzzle.id != id) it,
      if (!current.isOnceMore && !after.last!.event.isSolved && !after.isLeftOut)
        (puzzle: after, isOnceMore: true),
    ];
  });

  void _next() => setState(() {
    _done++;
    _left = _left.sublist(1);
  });

  void _close() => context.go(spacedSetLocation(widget.id));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final set = ref.watch(spacedSetProvider(widget.id));
    if (set == null) return const SetGone();
    final current = _left.firstOrNull;
    if (current == null) {
      return TrainingPage(
        title: set.name,
        onBack: _close,
        backLabel: l10n.backToSet,
        child: _results.isEmpty
            ? TrainingMessage(
                l10n.nothingDue,
                action: FilledButton(onPressed: _close, child: Text(l10n.finish)),
              )
            : _Summary(
                [..._results.values],
                more: _trainingOf(set).length,
                onGoOn: () => setState(_begin),
                onClose: _close,
              ),
      );
    }
    final (:puzzle, :isOnceMore) = current;
    final doneAgain = math.max(0, _done - _count);
    return SpacedExercise(
      key: ValueKey(_done),
      set: set,
      puzzle: puzzle,
      isOnceMore: isOnceMore,
      comesOnceMore: true,
      progress: ExerciseProgress(
        title: l10n.inThisTraining,
        number: math.min(_done + 1, _count),
        count: _count,
        results: [..._answers],
        again: doneAgain + _left.where((it) => it.isOnceMore).length,
        numberAgain: isOnceMore ? doneAgain + 1 : null,
      ),
      onFinished: _finish,
      onLeftOut: _remember,
      nextLabel: _left.length == 1 ? l10n.finish : l10n.nextPuzzle,
      onNext: _next,
      onClose: _close,
    );
  }
}

/// How the training went, and when its puzzles come back.
class _Summary extends StatelessWidget {
  const _Summary(this.results, {required this.more, required this.onGoOn, required this.onClose});

  final List<SpacedPuzzle> results;

  /// How many more there are to do now.
  final int more;

  final VoidCallback onGoOn;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final begun = results.where((it) => it.answers == 1).length;
    final known = results.where((it) => it.last!.event.isSolved).length;
    final time = results.fold(Duration.zero, (sum, it) => sum + it.last!.time);
    final away = [for (final puzzle in results) ?puzzle.daysAway];
    int within(int from, int to) => away.where((days) => days >= from && days <= to).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        Icon(Icons.check_circle_outline, size: 48, color: theme.colorScheme.primary),
        const SizedBox(height: 16),
        Semantics(
          liveRegion: true,
          child: Text(
            l10n.knownToday(known, results.length),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleLarge,
          ),
        ),
        const SizedBox(height: 20),
        StatisticsRow(l10n.timePerPuzzle, (time ~/ results.length).inWords(l10n)),
        if (begun > 0) StatisticsRow(l10n.newLearned, '$begun'),
        StatisticsTitle(l10n.whatComesNext),
        for (final (label, count) in [
          (l10n.tomorrow, within(0, 1)),
          (l10n.inTwoToSeven, within(2, 7)),
          (l10n.later, within(8, math.max(8, away.fold(0, math.max)))),
          (l10n.leftOut, results.length - away.length),
        ])
          if (count > 0) StatisticsRow(label, '$count'),
        const SizedBox(height: 28),
        Center(
          child: more == 0
              ? FilledButton(onPressed: onClose, child: Text(l10n.finish))
              : Column(
                  children: [
                    FilledButton(onPressed: onGoOn, child: Text(l10n.goOnWith(more))),
                    const SizedBox(height: 8),
                    TextButton(onPressed: onClose, child: Text(l10n.enoughForToday)),
                  ],
                ),
        ),
      ],
    );
  }
}
