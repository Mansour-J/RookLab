import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/exercises/review_words.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/material_balance.dart';
import 'package:rooklab/notation/move_words.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/notation/score_tile.dart';
import 'package:rooklab/notation/score_words.dart';

/// What to know about the last move, and the way to the next mistake. Always as high, so that nothing moves from one
/// move to the next.
class ReviewPanel extends ConsumerWidget {
  const ReviewPanel(this.id, {super.key});

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(reportProvider(id));
    final report = state?.report;
    if (state == null || report == null) return const SizedBox();
    final controller = ref.read(reportProvider(id).notifier);
    final theme = Theme.of(context);
    final faint = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: MediaQuery.textScalerOf(context).scale(context.hasMouse ? 84 : 92),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
            child: switch (state.game) {
              Game(isAtStart: true) => Align(
                alignment: Alignment.centerLeft,
                child: Text(l10n.goThroughGame, style: faint),
              ),
              Game(isMainLine: true) => _Review(
                report.moves[state.index - 1],
                onShowBest: controller.showBest,
              ),
              _ => Align(
                alignment: Alignment.centerLeft,
                child: Text(l10n.engineLine, style: faint),
              ),
            },
          ),
        ),
        if (state.keyMoments.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                _ToMoment(id, -1),
                Expanded(
                  child: Text(
                    state.momentInWords(l10n),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.merge(faint),
                  ),
                ),
                _ToMoment(id, 1),
              ],
            ),
          ),
      ],
    );
  }
}

/// The same in one line, for a phone: how the last move was, and which mistake it is. A tap leads to why it was one.
/// It is as high whatever it says.
class ReviewLine extends ConsumerWidget {
  const ReviewLine(this.id, {super.key, required this.onWhy});

  final String id;
  final VoidCallback onWhy;

  static double heightOf(BuildContext context) =>
      math.max(48, MediaQuery.textScalerOf(context).scale(40));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(reportProvider(id));
    final report = state?.report;
    if (state == null || report == null) return const SizedBox();
    final theme = Theme.of(context);
    final count = state.keyMoments.length;
    final (text, spoken, move, details) = switch (state.game) {
      Game(isAtStart: true) => (
        count == 0 ? l10n.goThroughGame : l10n.mistakesToSee(count),
        null,
        null,
        null,
      ),
      Game(isMainLine: true) => () {
        final move = report.moves[state.index - 1];
        final best = move.best;
        String inWords(String headline, String Function(MoveNode move) nameOf) =>
            [headline, if (best != null) l10n.bestWas(nameOf(best))].join('. ');
        return (
          inWords(move.headline(l10n), (move) => move.figurine),
          inWords(move.spokenHeadline(l10n), (move) => move.inWords(l10n)),
          move,
          state.momentNumber == null ? move.after.score.inWords(l10n) : state.momentInWords(l10n),
        );
      }(),
      _ => (l10n.engineLine, null, null, null),
    };
    return SizedBox(
      height: heightOf(context),
      child: Row(
        children: [
          if (count > 0) _ToMoment(id, -1),
          Expanded(
            child: Semantics(
              button: true,
              liveRegion: true,
              child: InkWell(
                onTap: onWhy,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (move != null) ...[
                            Icon(move.icon, size: 16, color: move.color(theme.colorScheme)),
                            const SizedBox(width: 6),
                          ],
                          Flexible(
                            child: Text(
                              text,
                              semanticsLabel: spoken,
                              maxLines: details == null ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: theme.textTheme.titleSmall?.copyWith(height: 1.25),
                            ),
                          ),
                        ],
                      ),
                      if (details != null)
                        Text(
                          details,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (count > 0) _ToMoment(id, 1),
        ],
      ),
    );
  }
}

/// Leads to the mistake before the current move, or to the next one.
class _ToMoment extends ConsumerWidget {
  const _ToMoment(this.id, this.offset);

  final String id;
  final int offset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(reportProvider(id))!;
    return IconButton(
      onPressed: ref.read(reportProvider(id).notifier).toMomentFrom(state, offset),
      tooltip: withKey(
        context,
        offset < 0 ? l10n.previousMistake : l10n.nextMistake,
        offset < 0 ? Keys.up : Keys.down,
      ),
      icon: Icon(offset < 0 ? Icons.keyboard_double_arrow_left : Icons.keyboard_double_arrow_right),
    );
  }
}

extension on ReportState {
  /// Such as "Mistake 2 of 5".
  String momentInWords(AppLocalizations l10n) => switch (momentNumber) {
    final number? => l10n.mistakeNumberOf(number, keyMoments.length),
    null => l10n.mistakesInGame(keyMoments.length),
  };
}

extension on ReviewedMove {
  /// What would have been better, if there is something to say about the move.
  MoveNode? get best {
    final better = judgement == null ? null : before.line.firstOrNull;
    return better == null ? null : Game(positionBefore).play(better).moves.single;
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
    final best = move.best;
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
                  l10n.bestWas(best.figurine),
                  semanticsLabel: l10n.bestWas(best.inWords(l10n)),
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
