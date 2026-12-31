import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/features/training/reviewed_puzzles.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';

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
        final index => PuzzleReview(
          widget.toReview,
          index: index,
          closeLabel: l10n.backToResult,
          onSelected: _review,
        ),
      },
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
              ReviewedPuzzleRow(item, onTap: () => _review(index)),
          ],
        ],
      ),
    );
  }
}
