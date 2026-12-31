import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/training.dart';

/// Asks for the moves of an opening that is due. A line that the user has never played is shown first.
///
/// Give it another key for another opening.
class OpeningExercise extends ConsumerStatefulWidget {
  const OpeningExercise({
    super.key,
    required this.review,
    required this.progress,
    this.subtitle,
    this.onFinished,
    required this.nextLabel,
    required this.onNext,
    required this.onClose,
  });

  final ReviewRow review;
  final ExerciseProgress progress;
  final String? subtitle;

  /// Called when the result is stored.
  final ValueChanged<ExerciseOutcome>? onFinished;

  final String nextLabel;
  final VoidCallback onNext;
  final VoidCallback onClose;

  @override
  ConsumerState<OpeningExercise> createState() => _OpeningExerciseState();
}

class _OpeningExerciseState extends ConsumerState<OpeningExercise> {
  late bool _isGuided = ref
      .read(trainingProvider)
      .attempts
      .every((it) => it.kind != TrainingKind.opening || it.item != widget.review.item);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final OpeningExercise(:review, :subtitle, :nextLabel, :onNext, :onClose) = widget;
    final line = OpeningLine.parse(review.item);
    final book = ref.watch(openingBookProvider).value;
    return ExerciseView(
      key: ValueKey(_isGuided),
      isGuided: _isGuided,
      exercise: line.start(),
      title: book?.nameOf(Opening.gameOf(line.moves))?.name ?? l10n.openingsTitle,
      subtitle: subtitle,
      progress: widget.progress,
      question: l10n.openingQuestion,
      onFinished: (outcome) {
        ref
            .read(trainingProvider.notifier)
            .finishReview(TrainingKind.opening, review, isSolved: outcome.isSolved);
        ref.read(countProvider)(
          Event.exerciseFinish(TrainingKind.opening, isSolved: outcome.isSolved),
        );
        widget.onFinished?.call(outcome);
      },
      nextLabel: _isGuided ? l10n.nowAlone : nextLabel,
      onNext: _isGuided ? () => setState(() => _isGuided = false) : onNext,
      onClose: onClose,
    );
  }
}
