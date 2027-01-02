import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/exercises/practice_view.dart';
import 'package:rooklab/exercises/study_exercise.dart';
import 'package:rooklab/features/training/opening_exercise.dart';
import 'package:rooklab/features/training/spaced_exercise.dart';
import 'package:rooklab/features/training/today_end.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/features/training/trap_exercise.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';

/// One training for all that is due today, or for a part of it, whatever kind it is. After that, the new puzzles of a
/// set can follow.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key, required this.part, this.parent = '/training'});

  /// Which of it.
  final DuePart part;

  /// Where closing leads.
  final String parent;

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

/// Something that is due, with the mistake if it is one. That has to be read first.
typedef _Task = ({Due due, Mistake? mistake});

class _TodayScreenState extends ConsumerState<TodayScreen> {
  /// What is still to be done of what was due when the page opened. A game can be deleted in the meantime.
  late List<Due> _waiting;

  /// What the user works on. Null when they are through.
  _Task? _task;

  /// Whether these are new puzzles, and not something that is due.
  late bool _areNew;

  final _done = <Due>[];

  /// Whether each of those was right at once.
  final _results = <bool>[];

  /// How many there are, with those that are done.
  int _count = 0;

  /// How many are left for another time.
  int _later = 0;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  /// With nothing to repeat, it begins with the new puzzles that would come after that.
  void _begin() {
    final due = ref.read(duePartProvider(widget.part));
    _start(due.take(maxAtOnce).toList(), areNew: false);
    _later = math.max(0, due.length - maxAtOnce);
    if (_task == null) _learn();
  }

  void _learn() {
    if (ref.read(waitingProvider(widget.part)).fresh case (:final set, :final puzzles)) {
      _start([for (final puzzle in puzzles) DuePuzzle(set, puzzle)], areNew: true);
    }
  }

  void _start(List<Due> tasks, {required bool areNew}) {
    _waiting = tasks;
    _later = 0;
    _areNew = areNew;
    _done.clear();
    _results.clear();
    _goOn();
  }

  void _goOn() {
    // As it is now: the answers in a repertoire may have changed.
    final due = {
      for (final it in [
        ...ref.read(duePartProvider(widget.part)),
        if (_areNew)
          for (final set in ref.read(spacedProvider))
            for (final puzzle in set.fresh) DuePuzzle(set, puzzle),
      ])
        it: it,
    };
    _waiting = [for (final it in _waiting) ?due[it]];
    _task = null;
    while (_task == null && _waiting.isNotEmpty) {
      final next = _waiting.removeAt(0);
      if (next is DueMistake) {
        final mistake = ref.read(trainingProvider.notifier).readMistake(next.review);
        if (mistake != null) _task = (due: next, mistake: mistake);
      } else {
        _task = (due: next, mistake: null);
      }
    }
    _count = _done.length + (_task == null ? 0 : 1) + _waiting.length;
  }

  void _next() => setState(_goOn);

  void _close() => context.go(widget.parent);

  void _finish(ExerciseOutcome outcome) => _add(isSolved: outcome.isSolved);

  void _add({required bool isSolved}) {
    _done.add(_task!.due);
    setState(() => _results.add(isSolved));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final task = _task;
    if (task == null) return _end(l10n);
    // After it is finished, it is among those that are done.
    final number = _count - _waiting.length;
    final key = ValueKey(task.due);
    final nextLabel = _waiting.isEmpty ? l10n.finish : l10n.nextOne;
    final progress = ExerciseProgress(
      title: widget.part == DuePart.mistakes ? l10n.inThisTraining : l10n.today,
      number: number,
      count: _count,
      results: [..._results],
      later: _later,
    );
    final training = ref.read(trainingProvider.notifier);
    return switch (task.due) {
      DueMistake(:final review) => PracticeView(
        key: key,
        title: l10n.yourMistakes,
        moments: [momentOf(task.mistake!, l10n)],
        progress: progress,
        lastLabel: nextLabel,
        onThrough: _next,
        onFinished: (_, outcome) {
          training.finishReview(TrainingKind.mistake, review, isSolved: outcome.isSolved);
          ref.read(countProvider)(
            Event.exerciseFinish(TrainingKind.mistake, isSolved: outcome.isSolved),
          );
          _finish(outcome);
        },
        onClose: _close,
      ),
      DueOpening(:final review) => OpeningExercise(
        key: key,
        review: review,
        subtitle: l10n.openingsTitle,
        progress: progress,
        onFinished: _finish,
        nextLabel: nextLabel,
        onNext: _next,
        onClose: _close,
      ),
      DuePosition(:final saved, :final position) => ExerciseView(
        key: key,
        exercise: position.start(),
        title: saved.name,
        subtitle: l10n.repertoires,
        progress: progress,
        question: l10n.repertoireQuestion,
        onFinished: (outcome) {
          training.finishPosition(position, isSolved: outcome.isSolved);
          _finish(outcome);
        },
        nextLabel: nextLabel,
        onNext: _next,
        onClose: _close,
      ),
      DueStudy(:final card) => StudyExercise(
        card,
        key: key,
        subtitle: l10n.studies,
        progress: progress,
        onFinished: _finish,
        nextLabel: nextLabel,
        onNext: _next,
        onClose: _close,
      ),
      DueTrap(:final trap) => TrapExercise(
        key: key,
        trap: trap,
        subtitle: l10n.trapsTitle,
        progress: progress,
        onFinished: _finish,
        nextLabel: nextLabel,
        onNext: _next,
        onClose: _close,
      ),
      DuePuzzle(:final set, :final puzzle) => SpacedExercise(
        key: key,
        set: set,
        puzzle: puzzle,
        subtitle: l10n.spaced,
        progress: progress,
        onFinished: (_, {required isKnown}) => _add(isSolved: isKnown),
        nextLabel: nextLabel,
        onNext: _next,
        onClose: _close,
      ),
    };
  }

  /// How it went, and what else there is.
  Widget _end(AppLocalizations l10n) {
    const nothing = (fresh: null, cycle: null);
    final hasDone = _done.isNotEmpty;
    // If nothing of it could be read, there is no use in trying again.
    final more = hasDone ? math.min(ref.watch(duePartProvider(widget.part)).length, maxAtOnce) : 0;
    final waiting = more == 0 ? ref.watch(waitingProvider(widget.part)) : nothing;
    final hasMore = waiting.fresh != null || waiting.cycle != null;
    final solved = _results.where((it) => it).length;
    final tomorrow = ref.watch(dueTomorrowProvider).where(_done.contains).length;
    return TrainingPage(
      title: widget.part == DuePart.mistakes ? l10n.yourMistakes : l10n.today,
      width: hasMore ? PageWidth.full : PageWidth.text,
      onBack: _close,
      backLabel: widget.parent == '/training' ? null : l10n.back,
      child: hasDone || hasMore
          ? TodayEnd(
              title: switch (null) {
                _ when !hasDone => l10n.dueCount(0),
                _ when _areNew => l10n.newPuzzlesDone(_done.length),
                _ when more > 0 => l10n.repeatedCount(_done.length),
                _ => l10n.everythingRepeated,
              },
              text: [
                if (hasDone)
                  _areNew
                      ? l10n.solvedToday(solved, _done.length)
                      : l10n.knownToday(solved, _done.length),
                if (tomorrow > 0) '${l10n.comesBackCount(tomorrow, l10n.inDays(1))}.',
              ].join(' '),
              goOn: more == 0
                  ? null
                  : (label: l10n.goOnWith(more), onPressed: () => setState(_begin)),
              waiting: waiting,
              onLearn: () => setState(_learn),
              onClose: _close,
            )
          : const _Nothing(),
    );
  }
}

class _Nothing extends StatelessWidget {
  const _Nothing();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return TrainingMessage(
      l10n.nothingDue,
      action: FilledButton(
        onPressed: () => context.go('/training/puzzles'),
        child: Text(l10n.solvePuzzles),
      ),
    );
  }
}
