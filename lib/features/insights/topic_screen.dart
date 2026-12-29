import 'package:dartchess/dartchess.dart' show Position, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/chessboard/play_from.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/exercises/practice_view.dart';
import 'package:rooklab/exercises/review_words.dart';
import 'package:rooklab/features/insights/insights_scope.dart';
import 'package:rooklab/features/insights/topic_words.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/notation/score_words.dart';

/// What there is to see at an [Occurrence].
typedef _Moment = ({
  /// The move that is meant. Null at the start of a game.
  ReviewedMove? move,
  EngineLimit limit,
  Side side,
  String? players,
  String? occasion,

  /// Where the user could play on.
  Position position,
});

/// Only read when it comes into sight.
final _momentProvider = Provider.autoDispose.family<_Moment?, (Occurrence, Side)>((ref, key) {
  final (occurrence, side) = key;
  final game = ref.read(gameLibraryProvider.notifier).read(occurrence.game);
  if (game == null || game.analysis == null) return null;
  final report = GameReport(game.game, game.analysis!);
  final move = occurrence.ply == 0 ? null : report.moves.elementAtOrNull(occurrence.ply - 1);
  return (
    move: move,
    limit: report.limit,
    side: side,
    players: game.game.tags.players,
    occasion: {'Date': ?game.row.date}.occasion,
    position: move?.node.position ?? game.game.start.position,
  );
});

/// The moments in the games of a group that a topic is about.
class TopicScreen extends ConsumerStatefulWidget {
  const TopicScreen(
    this.topicId, {
    super.key,
    required this.group,
    required this.path,
    required this.parent,
  });

  final GameGroup group;

  /// Where the pages of the topics are, and where going back leads.
  final String path;
  final String parent;

  final String topicId;

  @override
  ConsumerState<TopicScreen> createState() => _TopicScreenState();
}

class _TopicScreenState extends ConsumerState<TopicScreen> {
  /// What the user is practising, if they are.
  List<PracticeMoment>? _practice;

  /// As many as one can do in one go.
  static const _maxPractice = 10;

  void _startPractice(List<Occurrence> occurrences, Map<String, Side> sides) {
    final l10n = AppLocalizations.of(context);
    final moments = <PracticeMoment>[];
    for (final occurrence in occurrences) {
      if (moments.length == _maxPractice) break;
      if (ref.read(_momentProvider((occurrence, sides[occurrence.game]!)))
          case (move: final move?, :final limit, :final players, side: _, occasion: _, position: _)
          when move.judgement != null) {
        moments.add((move: move, limit: limit, title: players ?? l10n.game));
      }
    }
    if (moments.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.noMistakes)));
      return;
    }
    setState(() => _practice = moments);
  }

  void _stopPractice() => setState(() => _practice = null);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final insights = ref.watch(insightsProvider(widget.group));
    final isComplete = ref.watch(
      insightGamesProvider(widget.group).select((state) => state.isComplete),
    );
    if (_practice case final moments?) {
      // Going back leads to the list first.
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _stopPractice();
        },
        child: PracticeView(moments: moments, onClose: _stopPractice),
      );
    }

    final topic = insights.topic(widget.topicId);
    final occurrences = topic == null ? const <Occurrence>[] : insights.of(topic);
    final sides = {for (final game in insights.games) game.row.id: game.side};
    final about = topic?.about(l10n, insights);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.go(widget.parent),
          tooltip: l10n.back,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(topic?.title(l10n, insights) ?? widget.group.titleIn(l10n, ref)),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: topic == null
              ? Center(
                  child: isComplete ? Text(l10n.noSuchTopic) : const CircularProgressIndicator(),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 24),
                  itemCount: occurrences.length + 1,
                  itemBuilder: (context, index) => index > 0
                      ? _MomentRow(
                          occurrences[index - 1],
                          side: sides[occurrences[index - 1].game]!,
                          topic: topic,
                          location: '${widget.path}/${topic.id}',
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
                                  onPressed: () => _startPractice(occurrences, sides),
                                  icon: const Icon(Icons.replay),
                                  label: Text(l10n.practiseThese),
                                ),
                              ],
                            ],
                          ),
                        ),
                ),
        ),
      ),
    );
  }
}

extension on Topic {
  /// Whether there was something better to play at each of its moments.
  bool get isAboutMistakes => switch (this) {
    Strength() || Finding.unconverted || Finding.resigned => false,
    IdeaTopic(:final use) => use != IdeaUse.taken,
    _ => true,
  };

  /// Whether the user can learn from playing on.
  bool get isToPlayOn => this == Finding.unconverted || this == Finding.resigned;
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
    final moment = ref.watch(_momentProvider((occurrence, side)));
    if (moment == null) return const SizedBox();

    final (:move, :players, :occasion, :position, side: _, limit: _) = moment;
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
                          if (occasion != null) Text(occasion, style: faint),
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
