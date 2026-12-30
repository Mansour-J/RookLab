import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/exercises/puzzle_collections.dart';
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
  const PuzzleScreen({super.key});

  @override
  ConsumerState<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends ConsumerState<PuzzleScreen> {
  Puzzle? _puzzle;
  PuzzleTheme? _theme;

  /// By how much the rating changed after the current puzzle. Null until it is done.
  int? _change;

  /// Goes up with each choice, because the user may want something else before there is an answer.
  int _choice = 0;

  /// Whether there is no puzzle to be had.
  bool _hasFailed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_next());
  }

  /// The puzzle stays until there is another.
  Future<void> _next() async {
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
    final change = ref
        .read(trainingProvider.notifier)
        .finishPuzzle(_puzzle!, isSolved: isSolved, hadHint: outcome == ExerciseOutcome.helped);
    ref.read(countProvider)(
      Event.exerciseFinish(TrainingKind.puzzle, isSolved: isSolved, rating: _puzzle!.rating),
    );
    setState(() => _change = change);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final puzzle = _puzzle;
    if (_hasFailed) {
      return TrainingPage(
        title: l10n.puzzles,
        child: TrainingMessage(l10n.noPuzzles, icon: Icons.error_outline),
      );
    }
    // This takes a moment the first time.
    if (puzzle == null) return const Scaffold();

    final exercise = puzzle.start();
    final faint = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final rating = ref.watch(trainingProvider.select((state) => state.puzzleRating));
    return ExerciseView(
      key: ObjectKey(puzzle),
      exercise: exercise,
      title: l10n.puzzles,
      subtitle: _theme?.label(l10n) ?? l10n.allThemes,
      action: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _CollectionButton(onChanged: () => unawaited(_next())),
          _ThemeMenu(
            selected: _theme,
            onSelected: (theme) {
              _theme = theme;
              unawaited(_next());
            },
          ),
        ],
      ),
      question: l10n.puzzleQuestion(exercise.side.name),
      seenText: l10n.puzzleSeen,
      detailsOf: (exercise) => [
        const SizedBox(height: 12),
        if (_change case final change?) ...[
          Text(
            change == 0
                ? l10n.ratingStays(rating)
                : l10n.ratingChange(rating, change < 0 ? '−${-change}' : '+$change'),
            style: faint,
          ),
          // Not before, because it would help too much.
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
        ] else if (exercise.game.moves.any((it) => it.side == exercise.side) ||
            exercise.outcome != ExerciseOutcome.found)
          Text(l10n.ratingIs(rating), style: faint)
        else
          // As long as it can still be decided what it costs.
          Text(l10n.ratingAndRules(rating), style: faint),
      ],
      onFinished: _finish,
      nextLabel: l10n.nextPuzzle,
      onNext: () => unawaited(_next()),
      onClose: () => context.go('/training'),
    );
  }
}

/// Leads to other puzzles than those that come with the app.
class _CollectionButton extends ConsumerWidget {
  const _CollectionButton({required this.onChanged});

  /// Called after the user has chosen another collection.
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return IconButton(
      tooltip: l10n.chooseCollection,
      icon: const Icon(Icons.library_books_outlined),
      onPressed: () async {
        final before = ref.read(usedCollectionProvider);
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            scrollable: true,
            // A phone has no room for wide margins.
            insetPadding: const EdgeInsets.all(16),
            contentPadding: const EdgeInsets.fromLTRB(24, 16, 16, 16),
            title: Text(l10n.chooseCollection),
            content: SizedBox(
              width: 420,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.aboutCollections),
                  const SizedBox(height: 8),
                  const PuzzleCollections(),
                ],
              ),
            ),
            actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close))],
          ),
        );
        if (context.mounted && ref.read(usedCollectionProvider) != before) onChanged();
      },
    );
  }
}

class _ThemeMenu extends StatelessWidget {
  const _ThemeMenu({required this.selected, required this.onSelected});

  final PuzzleTheme? selected;
  final ValueChanged<PuzzleTheme?> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return IconButton(
      tooltip: l10n.chooseTheme,
      icon: const Icon(Icons.filter_list),
      onPressed: () async {
        // A record, because null means that nothing was chosen.
        final choice = await showDialog<(PuzzleTheme?,)>(
          context: context,
          builder: (context) => SimpleDialog(
            title: Text(l10n.chooseTheme),
            children: [
              for (final theme in [null, ...PuzzleTheme.values])
                AsButton(
                  child: SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, (theme,)),
                    child: Semantics(
                      selected: theme == selected,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            Expanded(child: Text(theme?.label(l10n) ?? l10n.allThemes)),
                            if (theme == selected) const Icon(Icons.check, size: 20),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
        if (choice != null) onSelected(choice.$1);
      },
    );
  }
}
