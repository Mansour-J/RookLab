import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/exercises/practice_view.dart';
import 'package:rooklab/features/training/opening_exercise.dart';
import 'package:rooklab/features/training/spaced_exercise.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/features/training/trap_exercise.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/training.dart';

/// One training for all that is due today, whatever kind it is.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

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

  int _done = 0;
  int _solved = 0;

  /// How many there are, with those that are done.
  int _count = 0;

  @override
  void initState() {
    super.initState();
    _begin();
  }

  void _begin() {
    _waiting = ref.read(dueProvider).take(maxAtOnce).toList();
    _done = _solved = 0;
    _goOn();
  }

  void _goOn() {
    // As it is now: the answers in a repertoire may have changed.
    final due = {for (final it in ref.read(dueProvider)) it: it};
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
    _count = _done + (_task == null ? 0 : 1) + _waiting.length;
  }

  void _next() => setState(_goOn);

  void _close() => context.go('/training');

  void _finish(ExerciseOutcome outcome) => _add(isSolved: outcome.isSolved);

  void _add({required bool isSolved}) {
    _done++;
    if (isSolved) _solved++;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final task = _task;
    if (task == null) {
      return TrainingPage(title: l10n.today, child: _done == 0 ? const _Nothing() : _through(l10n));
    }
    // After it is finished, it is among those that are done.
    final number = _count - _waiting.length;
    final key = ValueKey(task.due);
    final nextLabel = _waiting.isEmpty ? l10n.finish : l10n.nextOne;
    String subtitle(String kind) => l10n.numberOfKind(number, _count, kind);
    final training = ref.read(trainingProvider.notifier);
    return switch (task.due) {
      DueMistake(:final review) => PracticeView(
        key: key,
        moments: [momentOf(task.mistake!, l10n)],
        subtitleOf: (_) => subtitle(l10n.yourMistakes),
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
        subtitle: subtitle(l10n.openingsTitle),
        onFinished: _finish,
        nextLabel: nextLabel,
        onNext: _next,
        onClose: _close,
      ),
      DuePosition(:final saved, :final position) => ExerciseView(
        key: key,
        exercise: position.start(),
        title: saved.name,
        subtitle: subtitle(l10n.repertoires),
        question: l10n.repertoireQuestion,
        onFinished: (outcome) {
          training.finishPosition(position, isSolved: outcome.isSolved);
          _finish(outcome);
        },
        nextLabel: nextLabel,
        onNext: _next,
        onClose: _close,
      ),
      DueTrap(:final trap) => TrapExercise(
        key: key,
        trap: trap,
        subtitle: subtitle(l10n.trapsTitle),
        onFinished: _finish,
        nextLabel: nextLabel,
        onNext: _next,
        onClose: _close,
      ),
      DuePuzzle(:final set, :final puzzle) => SpacedExercise(
        key: key,
        set: set,
        puzzle: puzzle,
        subtitle: subtitle(l10n.spaced),
        onFinished: (after) => _add(isSolved: after.last!.event.isSolved),
        nextLabel: nextLabel,
        onNext: _next,
        onClose: _close,
      ),
    };
  }

  /// How it went, and what else there is.
  Widget _through(AppLocalizations l10n) {
    final more = math.min(ref.watch(dueProvider).length, maxAtOnce);
    return TrainingMessage(
      [l10n.knownToday(_solved, _done), if (more == 0) l10n.nothingDue].join('\n\n'),
      action: more == 0
          ? FilledButton(onPressed: _close, child: Text(l10n.finish))
          : Column(
              children: [
                FilledButton(onPressed: () => setState(_begin), child: Text(l10n.goOnWith(more))),
                const SizedBox(height: 8),
                TextButton(onPressed: _close, child: Text(l10n.enoughForToday)),
              ],
            ),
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
