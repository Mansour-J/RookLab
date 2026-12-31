import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chessboard/play_from.dart';
import 'package:rooklab/exercises/explanation_words.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/insights/explanation.dart';
import 'package:rooklab/insights/game_facts.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';

/// Answers the questions that a player has about the last move, if that was not a good one.
class ExplainPanel extends ConsumerWidget {
  const ExplainPanel(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(reportProvider(id));
    final report = state?.report;
    if (state == null || report == null) return const SizedBox();

    final controller = ref.read(reportProvider(id).notifier);
    final index = state.index;
    final isMainLine = state.game.isMainLine;
    final move = isMainLine && index > 0 ? report.moves[index - 1] : null;
    final isMistake = move?.judgement != null;
    final explanation = isMistake ? Explanation(move!) : null;
    List<MoveQuestion> ask(String Function(MoveNode move) nameOf) => [
      if (move != null && !isMistake)
        if (MoveIdeas.of(move.positionBefore, move.node.move).inWords(l10n) case final ideas
            when ideas.isNotEmpty)
          (question: l10n.whatDoesItDo, answer: ideas.join(' ')),
      if (explanation != null)
        ...ExplanationWords(l10n, explanation, user: state.side, nameOf: nameOf).questions,
      if (isMainLine && index == report.moves.length) ?_resignation(l10n, state, report, nameOf),
    ];
    final spoken = ask((move) => move.inWords(l10n));
    final questions = ask((move) => move.figurine);

    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        if (questions.isEmpty) ...[
          Text(
            move == null ? l10n.chooseAMistake : l10n.nothingWrong,
            style: theme.textTheme.bodyLarge,
          ),
          if (controller.keyMomentFrom(state, 1) != null) ...[
            const SizedBox(height: 12),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: () => controller.toKeyMoment(1),
                icon: const Icon(Icons.keyboard_double_arrow_right),
                label: Text(l10n.nextMistake),
              ),
            ),
          ],
        ],
        for (final (index, (:question, :answer)) in questions.indexed)
          MergeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    question,
                    style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    answer,
                    semanticsLabel: spoken[index].answer,
                    style: theme.textTheme.bodyLarge,
                  ),
                ],
              ),
            ),
          ),
        if (isMistake)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: () => ref.read(playFromProvider)(move!.positionBefore, move.node.side),
              icon: const Icon(Icons.play_arrow),
              label: Text(l10n.playOnInstead),
            ),
          ),
      ],
    );
  }

  /// Whether the side that gave up was right to do so.
  static MoveQuestion? _resignation(
    AppLocalizations l10n,
    ReportState state,
    GameReport report,
    String Function(MoveNode move) nameOf,
  ) {
    final side = Side.values.where((side) => hasResigned(state.game, side)).firstOrNull;
    if (side == null || report.moves.isEmpty) return null;
    final MoveNode(:position) = report.moves.last.node;
    final last = report.moves.last.after;
    final standing = Standing.of(last.score, side);
    // Nobody gives up when they are ahead. It was probably the clock.
    if (standing.index >= Standing.better.index) return null;
    final best = position.turn == side ? last.line.firstOrNull : null;
    return ExplanationWords.resigned(
      l10n,
      side: side,
      user: state.side,
      standing: standing,
      best: best == null ? null : Game(position).play(best).moves.single,
      nameOf: nameOf,
    );
  }
}
