import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/in_front.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/puzzle_choice.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';

/// Decides which puzzle comes next. Tests replace it.
final puzzleRandomProvider = Provider<math.Random>((ref) => math.Random());

/// One puzzle after the other, as hard as the user can handle.
class PuzzleScreen extends ConsumerStatefulWidget {
  const PuzzleScreen({super.key, this.theme, this.parent = '/training'});

  /// What the first ones are about. The user can change it. Null if that does not matter.
  final PuzzleTheme? theme;

  /// Where closing leads.
  final String parent;

  @override
  ConsumerState<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends ConsumerState<PuzzleScreen> {
  Puzzle? _puzzle;
  late PuzzleTheme? _theme = widget.theme;

  /// By how much the rating changed after the current puzzle. Null until it is done.
  int? _change;

  /// Whether the current puzzle was the last one that it took to find the level of the user.
  bool _isLevelNew = false;

  /// Goes up with each choice, because the user may want something else before there is an answer.
  int _choice = 0;

  /// Leads to the next puzzle by itself, if the user wants that.
  Timer? _goingOn;

  /// Long enough to see that the last move was right.
  static const _pause = Duration(milliseconds: 1500);

  /// Whether there is no puzzle to be had.
  bool _hasFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_next());
  }

  @override
  void dispose() {
    _goingOn?.cancel();
    super.dispose();
  }

  /// The puzzle stays until there is another.
  Future<void> _next() async {
    _goingOn?.cancel();
    final choice = ++_choice;
    final state = ref.read(trainingProvider);
    Puzzle? next;
    try {
      next = await choosePuzzle(
        ref.read(puzzleSourceProvider),
        rating: state.puzzleRating,
        done: {for (final attempt in state.puzzles) attempt.item, ?_puzzle?.id},
        theme: _theme,
        random: ref.read(puzzleRandomProvider),
      );
    } on Object catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while choosing a puzzle');
    }
    if (!mounted || choice != _choice) return;
    setState(() {
      _puzzle = next;
      _change = null;
      _hasFailed = next == null;
    });
  }

  void _finish(ExerciseOutcome outcome) {
    final isSolved = outcome.isSolved;
    _isLevelNew = ref.read(trainingProvider).puzzlesUntilRating == 1;
    final change = ref
        .read(trainingProvider.notifier)
        .finishPuzzle(_puzzle!, isSolved: isSolved, hadHint: outcome == ExerciseOutcome.helped);
    ref.read(countProvider)(
      Event.exerciseFinish(TrainingKind.puzzle, isSolved: isSolved, rating: _puzzle!.rating),
    );
    setState(() => _change = change);
    // After anything else, there is something to look at.
    if (outcome == ExerciseOutcome.found && ref.read(goesOnByItselfProvider)) {
      _goingOn = Timer(_pause, () {
        // Whoever is on the board with it, or chooses a theme, finds it again as it was.
        if (InFront.of(context)) unawaited(_next());
      });
    }
  }

  Future<void> _chooseTheme() async {
    final before = ref.read(usedCollectionProvider);
    final choice = await showPuzzleChoice(context, _theme);
    if (!mounted) return;
    if (choice == null && ref.read(usedCollectionProvider) == before) return;
    if (choice != null) _theme = choice.$1;
    unawaited(_next());
  }

  void _close() => context.go(widget.parent);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final puzzle = _puzzle;
    if (_hasFailed) {
      return TrainingPage(
        title: l10n.puzzles,
        onBack: _close,
        child: TrainingMessage(l10n.noPuzzles, icon: Icons.error_outline),
      );
    }
    // This takes a moment the first time.
    if (puzzle == null) return const Scaffold();

    final exercise = puzzle.start();
    final faint = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final (rating, puzzlesUntilRating) = ref.watch(
      trainingProvider.select((state) => (state.puzzleRating, state.puzzlesUntilRating)),
    );
    return ExerciseView(
      key: ObjectKey(puzzle),
      exercise: exercise,
      title: l10n.puzzles,
      action: Tooltip(
        message: l10n.chooseTheme,
        child: TextButton.icon(
          onPressed: () => unawaited(_chooseTheme()),
          icon: const Icon(Icons.filter_list),
          label: Text(
            _theme?.label(l10n) ?? l10n.allThemes,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      question: l10n.puzzleQuestion(exercise.side.name),
      seenText: l10n.puzzleSeen,
      aboutOf: (exercise) => [
        if (_change case final change?)
          Text(switch (change) {
            // The large steps of the first ones look like a punishment, and only say that nothing is known yet.
            _ when puzzlesUntilRating > 0 => l10n.findingLevel(puzzlesUntilRating),
            _ when _isLevelNew => l10n.levelFound(rating),
            0 => l10n.ratingStays(rating),
            _ => l10n.ratingChange(rating, change < 0 ? '−${-change}' : '+$change'),
          }, style: faint)
        else if (puzzlesUntilRating > 0)
          Text(l10n.findingLevel(puzzlesUntilRating), style: faint)
        else if (exercise.game.moves.any((it) => it.side == exercise.side) ||
            exercise.outcome != ExerciseOutcome.found)
          Text(l10n.ratingIs(rating), style: faint)
        else
          // As long as it can still be decided what it costs.
          Text(l10n.ratingAndRules(rating), style: faint),
      ],
      detailsOf: (exercise) => [
        // Not before, because it would help too much.
        if (exercise.isDone)
          Text(
            l10n.puzzleWas(
              puzzle.rating,
              [
                for (final theme in PuzzleTheme.values)
                  if (puzzle.themes.contains(theme)) theme.label(l10n),
              ].join(', '),
            ),
            style: faint,
          ),
      ],
      onFinished: _finish,
      nextLabel: l10n.nextPuzzle,
      onNext: () => unawaited(_next()),
      onClose: _close,
    );
  }
}
