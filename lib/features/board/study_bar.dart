import 'package:dartchess/dartchess.dart' show Move;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/studies/open_study.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/studies/study_cards.dart';
import 'package:rooklab/training/opening_builder.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/repertoire.dart';

/// Shows above the moves which study they belong to, and what can be done with it.
class WithStudyBar extends ConsumerWidget {
  const WithStudyBar({super.key, required this.builder});

  /// Builds the moves. Where there is little room, they get the bar, to let it scroll with them.
  final Widget Function(Widget? bar) builder;

  /// What the bar needs to stay in sight, and some moves with it.
  static const _minHeight = 240.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final study = ref.watch(boardStudyProvider);
    if (study == null) return builder(null);
    return LayoutBuilder(
      builder: (context, constraints) =>
          constraints.maxHeight < MediaQuery.textScalerOf(context).scale(_minHeight)
          ? builder(_StudyBar(study))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StudyBar(study),
                Expanded(child: builder(null)),
              ],
            ),
    );
  }
}

class _StudyBar extends ConsumerWidget {
  const _StudyBar(this.study);

  final Study study;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Material(
      color: theme.colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(start: 4, end: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: AsButton(
                    child: Tooltip(
                      message: l10n.studyOnBoard,
                      child: InkWell(
                        onTap: () => ref.read(openStudyPageProvider)(study.id),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Row(
                            children: [
                              Icon(Icons.bookmark, size: 20, color: theme.colorScheme.primary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  study.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                if (study.cards != null)
                  TextButton(
                    onPressed: () => ref.read(trainStudyProvider)(study.id),
                    child: Text(l10n.studyTrain),
                  ),
              ],
            ),
            if (study.cards == CardKind.opening) _Opening(study),
          ],
        ),
      ),
    );
  }
}

/// Helps to build up an opening: it adds what people play, and leads to where the user has no answer yet.
class _Opening extends ConsumerWidget {
  const _Opening(this.study);

  final Study study;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final coverage = ref.watch(studyCoverageProvider(study.id));
    final book = ref.watch(openingBookProvider).value;
    final game = ref.watch(boardControllerProvider.select((state) => state.game));
    if (coverage == null || book == null) return const SizedBox();
    final controller = ref.read(boardControllerProvider.notifier);
    final replies = game.position.turn == study.side ? const <Move>[] : missingReplies(game, book);
    // Where the user already is, they need nobody to lead them there.
    final name = positionName(game.position);
    final gap = coverage.gaps.where((it) => positionName(it.position) != name).firstOrNull;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 8, bottom: 4),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        children: [
          Text(
            l10n.covered(coverage.percent),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
          if (replies.isNotEmpty)
            TextButton.icon(
              onPressed: () => controller.extend(withReplies(game, replies)),
              icon: const Icon(Icons.playlist_add, size: 20),
              label: Text(l10n.studyAddReplies(replies.length)),
            ),
          // One thing after the other, because there is little room above the moves on a phone.
          if (replies.isEmpty && gap != null)
            TextButton.icon(
              onPressed: () => controller.extend(_goTo(game, gap)),
              icon: const Icon(Icons.arrow_forward, size: 20),
              label: Text(
                l10n.studyNextGap(gap.moves.join(' ').withFigurines),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            )
          else if (replies.isEmpty && coverage.gaps.isEmpty)
            Text(l10n.studyNoGaps, style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }

  /// Plays the moves that lead to the [gap], and adds those that are not there yet.
  static Game _goTo(Game game, Gap gap) =>
      gap.moves.fold(game.toStart(), (game, san) => game.play(game.position.parseSan(san)!));
}
