import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/chessboard/play_from.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/exercises/review_words.dart';
import 'package:rooklab/features/insights/topic_words.dart';
import 'package:rooklab/features/insights/topic_work.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/notation/date_words.dart';
import 'package:rooklab/notation/score_words.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

/// The moments in the games of a group that a topic is about.
class TopicScreen extends ConsumerWidget {
  const TopicScreen(
    this.topicId, {
    super.key,
    required this.group,
    required this.path,
    required this.parent,
    this.isAboutAll = false,
  });

  final GameGroup group;

  /// Where the pages of the topics are, and where going back leads.
  final String path;
  final String parent;

  final String topicId;

  /// Whether all games count, as on the page that led here.
  final bool isAboutAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final insights = ref.watch(isAboutAll ? allInsightsProvider(group) : insightsProvider(group));
    final isComplete = ref.watch(insightGamesProvider(group).select((state) => state.isComplete));
    final topic = insights.topic(topicId);
    final occurrences = topic == null ? const <Occurrence>[] : insights.of(topic);
    final sides = {for (final game in insights.games) game.row.id: game.side};
    final about = topic?.about(l10n, insights);
    return PageFrame(
      width: PageWidth.text,
      leading: IconButton(
        onPressed: () => context.go(parent),
        tooltip: l10n.back,
        icon: const Icon(Icons.arrow_back),
      ),
      title: Text(topic?.title(l10n, insights) ?? l10n.insightsTitle),
      body: topic == null
          ? Center(child: isComplete ? Text(l10n.noSuchTopic) : const CircularProgressIndicator())
          : ListView.builder(
              padding: const EdgeInsets.only(bottom: 24),
              itemCount: occurrences.length + 1,
              itemBuilder: (context, index) => index > 0
                  ? _MomentRow(
                      occurrences[index - 1],
                      side: sides[occurrences[index - 1].game]!,
                      topic: topic,
                      location: '$path/${topic.id}',
                      key: ValueKey(occurrences[index - 1]),
                    )
                  : Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (about != null)
                            Text(about, style: Theme.of(context).textTheme.bodyLarge),
                          if (topic.isAboutMistakes) ...[
                            const SizedBox(height: 12),
                            FilledButton.icon(
                              onPressed: () =>
                                  practise(context, ref, insights: insights, topic: topic),
                              icon: const Icon(Icons.replay),
                              label: Text(l10n.practiseThese),
                            ),
                          ],
                        ],
                      ),
                    ),
            ),
    );
  }
}

class _MomentRow extends ConsumerWidget {
  const _MomentRow(
    this.occurrence, {
    super.key,
    required this.side,
    required this.topic,
    required this.location,
  });

  final Occurrence occurrence;
  final Side side;

  /// Where the page about the topic is.
  final String location;
  final Topic topic;

  static const _boardSize = 96.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final moment = ref.watch(momentProvider((occurrence, side)));
    if (moment == null) return const SizedBox();

    final (:move, :players, :date, :position, side: _, user: _, limit: _) = moment;
    return Row(
      children: [
        Expanded(
          child: AsButton(
            child: InkWell(
              onTap: () => context.go('$location/${occurrence.game}?ply=${occurrence.ply}'),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  children: [
                    MiniBoard(
                      fen: position.fen,
                      lastMove: move?.node.onBoard,
                      size: _boardSize,
                      orientation: side,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (move != null && topic.isToPlayOn)
                            Text(move.after.score.inWords(l10n), style: theme.textTheme.titleSmall)
                          else if (move != null)
                            Text(
                              move.headline(l10n),
                              semanticsLabel: move.spokenHeadline(l10n),
                              style: theme.textTheme.titleSmall,
                            ),
                          const SizedBox(height: 2),
                          Text(players ?? l10n.game, style: faint),
                          if (dateInWords(l10n, date, now: ref.read(clockProvider)())
                              case final date?)
                            Text(date, style: faint),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (topic.isToPlayOn && position.hasSomeLegalMoves)
          IconButton(
            onPressed: () => ref.read(playFromProvider)(position, side),
            tooltip: l10n.playOnFromHere,
            icon: const Icon(Icons.play_arrow),
          ),
        const SizedBox(width: 4),
      ],
    );
  }
}
