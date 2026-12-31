import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/training.dart';

/// Asks for the moves of a repertoire: position by position those that are due and some new ones, or, if it
/// [isWhole], every line from the first move.
class TrainRepertoireScreen extends ConsumerStatefulWidget {
  const TrainRepertoireScreen(this.id, {super.key, this.isWhole = false});

  final String id;
  final bool isWhole;

  /// How many positions there are at a time.
  static const count = 20;

  @override
  ConsumerState<TrainRepertoireScreen> createState() => _TrainRepertoireScreenState();
}

class _TrainRepertoireScreenState extends ConsumerState<TrainRepertoireScreen> {
  late final SavedRepertoire? _saved = ref.read(savedRepertoiresProvider.notifier).find(widget.id);

  /// What there is to do when the page opens. The list does not change while the user works on it.
  late final List<({Exercise exercise, RepertoirePosition? position})> _exercises = () {
    final repertoire = _saved?.repertoire;
    if (repertoire == null) return const <({Exercise exercise, RepertoirePosition? position})>[];
    if (widget.isWhole) {
      return [for (final line in repertoire.lines) (exercise: line, position: null)];
    }
    final (:due, :unseen, known: _) = ref.read(trainingProvider).positionsIn(repertoire);
    return [
      for (final position in [...due, ...unseen].take(TrainRepertoireScreen.count))
        (exercise: position.start(), position: position),
    ];
  }();

  int _index = 0;

  /// How it went with those that are done.
  final _results = <bool>[];

  void _close() => context.go('/training/repertoire/${widget.id}');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_exercises.isEmpty) {
      return PageFrame(
        width: PageWidth.text,
        leading: IconButton(
          onPressed: _close,
          tooltip: l10n.back,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(_saved?.name ?? l10n.repertoires),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Text(l10n.nothingDue, textAlign: TextAlign.center),
          ),
        ),
      );
    }
    final (:exercise, :position) = _exercises[_index];
    final isLast = _index == _exercises.length - 1;
    return ExerciseView(
      key: ValueKey(_index),
      exercise: exercise,
      title: _saved!.name,
      progress: ExerciseProgress(
        title: l10n.inThisTraining,
        number: _index + 1,
        count: _exercises.length,
        results: [..._results],
      ),
      question: l10n.repertoireQuestion,
      seenText: position == null ? l10n.puzzleSeen : null,
      onFinished: (outcome) {
        // Going through everything is practice, and does not change when a position comes back.
        if (position != null) {
          ref.read(trainingProvider.notifier).finishPosition(position, isSolved: outcome.isSolved);
        }
        setState(() => _results.add(outcome.isSolved));
      },
      nextLabel: isLast ? l10n.finish : l10n.nextOne,
      onNext: isLast ? _close : () => setState(() => _index++),
      onClose: _close,
    );
  }
}
