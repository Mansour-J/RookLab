import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/puzzles.dart';

/// A puzzle to look at again, and why.
typedef ReviewedPuzzle = ({Puzzle puzzle, String reason, bool isSolved});

/// How a run went: the score, the numbers behind it, and the puzzles that are worth another look.
class RunResult extends ConsumerStatefulWidget {
  const RunResult({
    super.key,
    required this.title,
    required this.reason,
    required this.score,
    required this.bestBefore,
    required this.numbers,
    required this.toReview,
    required this.againLabel,
    required this.onAgain,
    required this.onClose,
  });

  final String title;

  /// Why the run is over.
  final String reason;

  final int score;

  /// The best score of the other runs, or null if this was the first.
  final int? bestBefore;

  final List<(String label, String value)> numbers;
  final List<ReviewedPuzzle> toReview;
  final String againLabel;
  final VoidCallback onAgain;
  final VoidCallback onClose;

  @override
  ConsumerState<RunResult> createState() => _RunResultState();
}

class _RunResultState extends ConsumerState<RunResult> {
  /// The puzzle that is open, by its number in the list.
  int? _open;

  void _review(int? index) => setState(() => _open = index);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        _open == null ? widget.onClose() : _review(null);
      },
      child: switch (_open) {
        null => _page(l10n),
        final index => _exercise(l10n, index),
      },
    );
  }

  Widget _exercise(AppLocalizations l10n, int index) {
    final (:puzzle, :reason, isSolved: _) = widget.toReview[index];
    final exercise = puzzle.start();
    final isLast = index == widget.toReview.length - 1;
    return ExerciseView(
      key: ObjectKey(puzzle),
      exercise: exercise,
      title: l10n.reviewedPuzzle(index + 1, widget.toReview.length),
      subtitle: reason,
      question: l10n.puzzleQuestion(exercise.side.name),
      seenText: l10n.puzzleSeen,
      detailsOf: (_) => [const SizedBox(height: 12), Text(l10n.ratingIs(puzzle.rating))],
      // This is only to understand them, and changes neither the score nor the rating.
      onFinished: ({required isSolved}) {},
      nextLabel: isLast ? l10n.backToResult : l10n.nextPuzzle,
      onNext: () => _review(isLast ? null : index + 1),
      closeLabel: l10n.backToResult,
      onClose: () => _review(null),
    );
  }

  Widget _page(AppLocalizations l10n) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final RunResult(:score, :bestBefore, :numbers, :toReview) = widget;
    final isBest = score > (bestBefore ?? 0);
    return TrainingPage(
      title: widget.title,
      onBack: widget.onClose,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Semantics(
            container: true,
            liveRegion: true,
            child: Column(
              children: [
                Text(
                  widget.reason,
                  style: theme.textTheme.titleMedium,
                  textAlign: TextAlign.center,
                ),
                Text(
                  '$score',
                  style: theme.textTheme.displayLarge?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(l10n.puzzlesSolvedInRun(score), textAlign: TextAlign.center),
                const SizedBox(height: 4),
                if (isBest)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.emoji_events_outlined, color: colors.goodMove),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          bestBefore == null ? l10n.newBest : l10n.newBestAfter(bestBefore),
                          style: theme.textTheme.titleSmall,
                        ),
                      ),
                    ],
                  )
                else if (bestBefore != null)
                  Text(
                    l10n.yourBest(bestBefore),
                    style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: FilledButton.icon(
              onPressed: widget.onAgain,
              icon: const Icon(Icons.replay),
              label: Text(widget.againLabel),
            ),
          ),
          const SizedBox(height: 16),
          for (final (label, value) in numbers)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    Expanded(child: Text(label)),
                    const SizedBox(width: 16),
                    Text(value, style: theme.textTheme.titleSmall),
                  ],
                ),
              ),
            ),
          if (toReview.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 24, bottom: 4),
              child: Semantics(
                header: true,
                child: Text(l10n.worthAnotherLook, style: theme.textTheme.titleMedium),
              ),
            ),
            for (final (index, item) in toReview.indexed)
              _PuzzleRow(item, onTap: () => _review(index)),
          ],
        ],
      ),
    );
  }
}

class _PuzzleRow extends StatelessWidget {
  const _PuzzleRow(this.item, {required this.onTap});

  final ReviewedPuzzle item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (:puzzle, :reason, :isSolved) = item;
    // As the user first saw it, after the move of the other side.
    final exercise = puzzle.start().answer();
    return AsButton(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: AppTheme.cardRadius,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                MiniBoard(
                  fen: exercise.game.position.fen,
                  size: 72,
                  lastMove: exercise.line.first,
                  orientation: exercise.side,
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.ratingIs(puzzle.rating), style: theme.textTheme.titleSmall),
                      Text(
                        reason,
                        style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
                Icon(
                  isSolved ? Icons.hourglass_bottom : Icons.cancel,
                  size: 20,
                  color: isSolved ? colors.onSurfaceVariant : colors.blunder,
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
