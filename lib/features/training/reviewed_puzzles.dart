import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/puzzles.dart';

/// A puzzle to look at again, and why.
typedef ReviewedPuzzle = ({Puzzle puzzle, String reason, bool isSolved});

/// Lets the user try one of the [puzzles] again, and then the others. This is only to understand them, so nothing is
/// counted.
class PuzzleReview extends StatelessWidget {
  const PuzzleReview(
    this.puzzles, {
    super.key,
    required this.index,
    required this.closeLabel,
    required this.onSelected,
  });

  final List<ReviewedPuzzle> puzzles;
  final int index;

  /// Where closing leads.
  final String closeLabel;

  /// Called with the number of another puzzle, or with null to close this.
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (:puzzle, :reason, isSolved: _) = puzzles[index];
    final exercise = puzzle.start();
    final isLast = index == puzzles.length - 1;
    return ExerciseView(
      key: ObjectKey(puzzle),
      exercise: exercise,
      title: l10n.reviewedPuzzle(index + 1, puzzles.length),
      subtitle: reason,
      question: l10n.puzzleQuestion(exercise.side.name),
      seenText: l10n.puzzleSeen,
      detailsOf: (_) => [const SizedBox(height: 12), Text(l10n.ratingIs(puzzle.rating))],
      onFinished: (_) {},
      nextLabel: isLast ? closeLabel : l10n.nextPuzzle,
      onNext: () => onSelected(isLast ? null : index + 1),
      closeLabel: closeLabel,
      onClose: () => onSelected(null),
    );
  }
}

/// One of them in a list.
class ReviewedPuzzleRow extends StatelessWidget {
  const ReviewedPuzzleRow(this.item, {super.key, required this.onTap, this.menu});

  final ReviewedPuzzle item;
  final VoidCallback onTap;

  /// What else can be done with it, instead of a sign that says how it went.
  final Widget? menu;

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
                if (menu case final menu?)
                  menu
                else ...[
                  Icon(
                    isSolved ? Icons.hourglass_bottom : Icons.cancel,
                    size: 20,
                    color: isSolved ? colors.onSurfaceVariant : colors.blunder,
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
