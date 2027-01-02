import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/exercises/goal_exercise.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/studies/study_cards.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/study_training.dart';

/// Asks for what a card of a study is about, and remembers how it went.
///
/// Give it another key for another card.
class StudyExercise extends ConsumerStatefulWidget {
  const StudyExercise(
    this.card, {
    super.key,
    this.subtitle,
    required this.progress,
    required this.onFinished,
    required this.nextLabel,
    required this.onNext,
    required this.onClose,
  });

  final StudyCard card;
  final String? subtitle;
  final ExerciseProgress progress;

  /// Called when the result is stored.
  final ValueChanged<ExerciseOutcome> onFinished;

  final String nextLabel;
  final VoidCallback onNext;
  final VoidCallback onClose;

  @override
  ConsumerState<StudyExercise> createState() => _StudyExerciseState();
}

class _StudyExerciseState extends ConsumerState<StudyExercise> {
  /// A line can be chosen at random, and must not change while the user works on it.
  late final Exercise? _exercise = widget.card.start();

  void _finish(ExerciseOutcome outcome) {
    ref.read(studyCardsProvider.notifier).finish(widget.card, isSolved: outcome.isSolved);
    widget.onFinished(outcome);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final StudyExercise(:card, :subtitle, :progress, :nextLabel, :onNext, :onClose) = widget;
    final exercise = _exercise;
    if (exercise == null) {
      return GoalExercise(
        study: card.study,
        subtitle: subtitle,
        progress: progress,
        onFinished: _finish,
        nextLabel: nextLabel,
        onNext: onNext,
        onClose: onClose,
      );
    }
    return ExerciseView(
      exercise: exercise,
      title: card.study.name,
      subtitle: subtitle,
      progress: progress,
      question: card.study.cards == CardKind.opening
          ? l10n.studyPositionQuestion
          : l10n.studyLineQuestion,
      onFinished: _finish,
      nextLabel: nextLabel,
      onNext: onNext,
      onClose: onClose,
    );
  }
}
