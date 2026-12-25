import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/exercises/review_words.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/material_balance.dart';
import 'package:rooklab/notation/score_tile.dart';
import 'package:rooklab/notation/score_words.dart';

/// What to know about the last move. Always as high, so that nothing moves from one move to the next.
class ReviewPanel extends ConsumerWidget {
  const ReviewPanel(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(reportProvider(id));
    final report = state?.report;
    if (state == null || report == null) return const SizedBox();

    final faint = TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant);
    return ConstrainedBox(
      constraints: BoxConstraints(
        minHeight: MediaQuery.textScalerOf(context).scale(context.hasMouse ? 84 : 92),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 8, 8),
        child: switch (state.game) {
          Game(isAtStart: true) => Align(
            alignment: Alignment.centerLeft,
            child: Text(l10n.goThroughGame, style: faint),
          ),
          Game(isMainLine: true) => _Review(
            report.moves[state.index - 1],
            onShowBest: ref.read(reportProvider(id).notifier).showBest,
          ),
          _ => Align(
            alignment: Alignment.centerLeft,
            child: Text(l10n.engineLine, style: faint),
          ),
        },
      ),
    );
  }
}

class _Review extends StatelessWidget {
  const _Review(this.move, {required this.onShowBest});

  final ReviewedMove move;
  final ValueChanged<ReviewedMove> onShowBest;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final best = move.judgement == null ? null : move.before.line.firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(move.icon, size: 20, color: move.color(theme.colorScheme)),
            const SizedBox(width: 8),
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  move.headline(l10n),
                  semanticsLabel: move.spokenHeadline(l10n),
                  style: theme.textTheme.titleSmall,
                ),
              ),
            ),
            if (best != null)
              TextButton(
                onPressed: () => onShowBest(move),
                child: Text(
                  l10n.bestWas(Game(move.positionBefore).play(best).moves.single.figurine),
                ),
              )
            else
              const SizedBox(height: 48),
          ],
        ),
        Row(
          children: [
            ScoreTile(move.before.score),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Icon(Icons.arrow_forward, size: 16),
            ),
            ScoreTile(move.after.score),
            const SizedBox(width: 10),
            Expanded(
              child: Wrap(
                spacing: 12,
                alignment: WrapAlignment.spaceBetween,
                children: [
                  Text(
                    move.explanation(l10n) ?? move.after.score.inWords(l10n),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  for (final side in Side.values)
                    if (move.node.position.board.leadOf(side) > 0)
                      MaterialBalance(
                        board: move.node.position.board,
                        side: side,
                        name: side == Side.white ? l10n.white : l10n.black,
                      ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
