import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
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

  Puzzle? _choose() {
    final state = ref.read(trainingProvider);
    return choosePuzzle(
      ref.read(puzzlesProvider).requireValue,
      rating: state.puzzleRating,
      done: {for (final attempt in state.puzzles) attempt.item, ?_puzzle?.id},
      theme: _theme,
      random: ref.read(puzzleRandomProvider),
    );
  }

  void _next() => setState(() {
    _puzzle = _choose();
    _change = null;
  });

  void _finish({required bool isSolved}) {
    final change = ref.read(trainingProvider.notifier).finishPuzzle(_puzzle!, isSolved: isSolved);
    setState(() => _change = change);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final puzzles = ref.watch(puzzlesProvider);
    if (puzzles.hasError) {
      return TrainingPage(
        title: l10n.puzzles,
        child: TrainingMessage(l10n.noPuzzles, icon: Icons.error_outline),
      );
    }
    // This takes a moment the first time.
    if (!puzzles.hasValue) return const Scaffold();

    final puzzle = _puzzle ??= _choose()!;
    final exercise = puzzle.start();
    final faint = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);
    final rating = ref.watch(trainingProvider.select((state) => state.puzzleRating));
    return ExerciseView(
      key: ObjectKey(puzzle),
      exercise: exercise,
      title: l10n.puzzles,
      subtitle: _theme?.label(l10n) ?? l10n.allThemes,
      action: _ThemeMenu(
        selected: _theme,
        onSelected: (theme) {
          _theme = theme;
          _next();
        },
      ),
      question: l10n.puzzleQuestion(exercise.side.name),
      detailsOf: (_) => [
        const SizedBox(height: 12),
        if (_change case final change?) ...[
          Text(l10n.ratingChange(rating, change < 0 ? '−${-change}' : '+$change'), style: faint),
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
        ] else
          Text(l10n.ratingIs(rating), style: faint),
      ],
      onFinished: _finish,
      nextLabel: l10n.nextPuzzle,
      onNext: _next,
      onClose: () => context.go('/training'),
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
