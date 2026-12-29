import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/training.dart';

/// Plays through the openings that are due.
class RepeatOpeningsScreen extends ConsumerStatefulWidget {
  const RepeatOpeningsScreen({super.key});

  @override
  ConsumerState<RepeatOpeningsScreen> createState() => _RepeatOpeningsScreenState();
}

class _RepeatOpeningsScreenState extends ConsumerState<RepeatOpeningsScreen> {
  /// What is due when the page opens. The list does not change while the user works on it.
  late final _reviews = ref.read(trainingProvider).due(TrainingKind.opening);

  int _index = 0;

  /// A line that the user has never played is shown first.
  late bool _isGuided = _isNew;

  bool get _isNew =>
      _reviews.isNotEmpty &&
      ref
          .read(trainingProvider)
          .attempts
          .every((it) => it.kind != TrainingKind.opening || it.item != _reviews[_index].item);

  void _next() => setState(() {
    _index++;
    _isGuided = _isNew;
  });

  void _close() => context.go('/training/openings');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_reviews.isEmpty) {
      return TrainingPage(title: l10n.openingsTitle, child: TrainingMessage(l10n.nothingDue));
    }
    final line = OpeningLine.parse(_reviews[_index].item);
    final book = ref.watch(openingBookProvider).value;
    final isLast = _index == _reviews.length - 1;
    return ExerciseView(
      key: ValueKey((_index, _isGuided)),
      isGuided: _isGuided,
      exercise: line.start(),
      title: book?.nameOf(Opening.gameOf(line.moves))?.name ?? l10n.openingsTitle,
      subtitle: l10n.exerciseNumber(_index + 1, _reviews.length),
      question: l10n.openingQuestion,
      onFinished: ({required isSolved}) {
        ref
            .read(trainingProvider.notifier)
            .finishReview(TrainingKind.opening, _reviews[_index], isSolved: isSolved);
        ref.read(countProvider)(Event.exerciseFinish(TrainingKind.opening, isSolved: isSolved));
      },
      nextLabel: _isGuided
          ? l10n.nowAlone
          : isLast
          ? l10n.finish
          : l10n.nextOne,
      onNext: _isGuided
          ? () => setState(() => _isGuided = false)
          : isLast
          ? _close
          : _next,
      onClose: _close,
    );
  }
}
