import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';

/// Lets the user set a trap. Nobody can do that who has never seen it, so it is shown first then.
///
/// Give it another key for another trap.
class TrapExercise extends ConsumerStatefulWidget {
  const TrapExercise({
    super.key,
    required this.trap,
    required this.subtitle,
    this.progress,
    this.onFinished,
    required this.nextLabel,
    required this.onNext,
    required this.onClose,
  });

  final Trap trap;
  final String subtitle;
  final ExerciseProgress? progress;

  /// Called when the result is stored.
  final ValueChanged<ExerciseOutcome>? onFinished;

  final String nextLabel;
  final VoidCallback onNext;
  final VoidCallback onClose;

  @override
  ConsumerState<TrapExercise> createState() => _TrapExerciseState();
}

class _TrapExerciseState extends ConsumerState<TrapExercise> {
  late bool _isGuided = ref
      .read(trainingProvider)
      .reviews(TrainingKind.trap)
      .every((it) => it.item != widget.trap.name);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final TrapExercise(:trap, :subtitle, :nextLabel, :onNext, :onClose) = widget;
    return ExerciseView(
      key: ValueKey(_isGuided),
      isGuided: _isGuided,
      exercise: trap.start(),
      title: trap.title,
      subtitle: subtitle,
      progress: widget.progress,
      question: l10n.setTrap,
      aboutOf: (exercise) => [
        // Right after the move that loses, as long as nothing else was played.
        if (exercise.game.moves.length == trap.mistake && exercise.wrong == null)
          Text(l10n.trapWhereWrong),
      ],
      detailsOf: (exercise) => [if (exercise.isDone) Text(trap.idea(l10n))],
      onFinished: (outcome) {
        ref.read(trainingProvider.notifier).finishTrap(trap, isSolved: outcome.isSolved);
        ref.read(countProvider)(
          Event.exerciseFinish(TrainingKind.trap, isSolved: outcome.isSolved),
        );
        widget.onFinished?.call(outcome);
      },
      nextLabel: _isGuided ? l10n.nowAlone : nextLabel,
      onNext: _isGuided ? () => setState(() => _isGuided = false) : onNext,
      onClose: onClose,
    );
  }
}
