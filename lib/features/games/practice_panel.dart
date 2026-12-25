import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/games/review_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/move_judge.dart';
import 'package:rooklab/notation/move_words.dart';

/// Says what to look for, and what to think of the move that was tried.
class PracticePanel extends StatelessWidget {
  const PracticePanel(this.practice, {super.key});

  final Practice practice;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final Practice(:moment, :verdict, :isRevealed, :isChecking, :game) = practice;
    final tried = game.moves.lastOrNull;
    final isRepeated = tried?.move == moment.node.move;
    final colors = theme.colorScheme;

    final (icon, color, text) = switch (verdict) {
      _ when isRevealed => (Icons.lightbulb, colors.primary, l10n.bestWas(tried!.numbered)),
      _ when isChecking => (Icons.hourglass_top, colors.onSurfaceVariant, l10n.checkingMove),
      Verdict.best => (Icons.star, colors.goodMove, l10n.bestMoveFound),
      Verdict.good => (Icons.check_circle, colors.goodMove, l10n.goodMoveFound),
      Verdict.wrong => (
        Icons.cancel,
        colors.blunder,
        isRepeated ? l10n.sameMistake : l10n.notGoodEnough,
      ),
      null => (Icons.search, colors.primary, l10n.findBetterMove(moment.node.side.name)),
    };
    // The best move is still worth knowing if another one was good enough.
    final best = verdict == Verdict.good
        ? Game(moment.positionBefore).play(moment.before.line.first).moves.single
        : null;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          l10n.mistakeNumber(practice.number + 1, practice.moments.length),
          style: theme.textTheme.labelLarge?.copyWith(color: colors.onSurfaceVariant),
        ),
        const SizedBox(height: 8),
        Semantics(
          container: true,
          liveRegion: true,
          label: [
            text,
            ?tried?.inWords(l10n),
            if (best != null) l10n.bestWas(best.inWords(l10n)),
          ].join('. '),
          excludeSemantics: true,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tried == null || isRevealed ? text : '${tried.numbered}: $text',
                      style: theme.textTheme.titleMedium,
                    ),
                    if (best != null) Text(l10n.bestWas(best.numbered)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Text(
          l10n.playedInGame(moment.node.numbered, [?moment.explanation(l10n)].join()).trim(),
          style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
        ),
        if (practice.isDone && practice.isLast) ...[
          const SizedBox(height: 12),
          Text(l10n.solvedCount(practice.solved.length, practice.moments.length)),
        ],
      ],
    );
  }
}

/// What can be done while practising.
class PracticeControls extends ConsumerWidget {
  const PracticeControls(this.id, this.practice, {super.key});

  final String id;
  final Practice practice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(reportProvider(id).notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      child: OverflowBar(
        alignment: MainAxisAlignment.end,
        spacing: 8,
        children: practice.isDone
            ? [
                FilledButton(
                  onPressed: controller.nextMistake,
                  child: Text(practice.isLast ? l10n.finish : l10n.nextOne),
                ),
              ]
            : [
                TextButton(onPressed: controller.showAnswer, child: Text(l10n.showAnswer)),
                if (practice.verdict == Verdict.wrong)
                  FilledButton(onPressed: controller.tryAgain, child: Text(l10n.retry)),
              ],
      ),
    );
  }
}
