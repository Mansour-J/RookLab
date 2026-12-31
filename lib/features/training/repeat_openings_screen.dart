import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/features/training/opening_exercise.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/due.dart';

/// Plays through the openings that are due.
class RepeatOpeningsScreen extends ConsumerStatefulWidget {
  const RepeatOpeningsScreen({super.key});

  @override
  ConsumerState<RepeatOpeningsScreen> createState() => _RepeatOpeningsScreenState();
}

class _RepeatOpeningsScreenState extends ConsumerState<RepeatOpeningsScreen> {
  /// What is due when the page opens. The list does not change while the user works on it.
  late final _due = ref.read(dueProvider).whereType<DueOpening>().toList();

  int _index = 0;

  /// How it went with those that are done.
  final _results = <bool>[];

  void _close() => context.go('/training/openings');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_due.isEmpty) {
      return TrainingPage(title: l10n.openingsTitle, child: TrainingMessage(l10n.nothingDue));
    }
    final isLast = _index == _due.length - 1;
    return OpeningExercise(
      key: ValueKey(_index),
      review: _due[_index].review,
      progress: ExerciseProgress(
        title: l10n.inThisTraining,
        number: _index + 1,
        count: _due.length,
        results: [..._results],
      ),
      onFinished: (outcome) => setState(() => _results.add(outcome.isSolved)),
      nextLabel: isLast ? l10n.finish : l10n.nextOne,
      onNext: isLast ? _close : () => setState(() => _index++),
      onClose: _close,
    );
  }
}
