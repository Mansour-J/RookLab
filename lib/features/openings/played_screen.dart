import 'dart:async';

import 'package:dartchess/dartchess.dart' show Chess, Side;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chess/position_key.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/openings/book_moves.dart';
import 'package:rooklab/features/openings/opening_board.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/find_games.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/opening_loader.dart';
import 'package:rooklab/library/played_games.dart';
import 'package:rooklab/library/position_index.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/position_words.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

/// The position on the page about the openings of a group. Each group has its own.
final playedBoardProvider = NotifierProvider.family<OpeningBoard, OpeningBoardState, GameGroup>(
  (_) => OpeningBoard(),
);

/// The side whose games the page about the openings of a group shows.
final playedSideProvider = NotifierProvider.family<PlayedSide, Side, GameGroup>(
  (_) => PlayedSide(),
);

class PlayedSide extends Notifier<Side> {
  @override
  Side build() => Side.white;

  void select(Side side) => state = side;
}

/// Shows which moves somebody plays in the opening, how those games end, and what others play there.
class PlayedScreen extends ConsumerWidget {
  const PlayedScreen(this.group, {super.key, required this.parent, required this.filters});

  final GameGroup group;

  /// Where going back leads.
  final String parent;

  /// Chooses the speed and the period. Another feature has it, and the app brings both together.
  final Widget filters;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(playedBoardProvider(group));
    final (:game, :orientation) = state;
    final controller = ref.read(playedBoardProvider(group).notifier);
    final book = ref.watch(openingBookProvider).value;
    final Size(:width, :shortestSide) = MediaQuery.sizeOf(context);
    final fillsWidth = WindowSize.forWidth(width) == WindowSize.compact;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowLeft): controller.back,
        const SingleActivator(LogicalKeyboardKey.arrowRight): controller.forward,
        const SingleActivator(LogicalKeyboardKey.home): controller.toStart,
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: switch (WindowSize.forWidth(shortestSide)) {
                _ when fillsWidth => EdgeInsets.zero,
                WindowSize.compact => const EdgeInsets.all(8),
                _ => const EdgeInsets.all(24),
              },
              child: BoardLayout(
                header: _Header(group, opening: book?.nameOf(game)?.name, parent: parent),
                board: BoardView(
                  position: game.position,
                  lastMove: game.moves.lastOrNull?.onBoard,
                  orientation: orientation,
                  borderRadius: BorderRadius.circular(fillsWidth ? 0 : 4),
                  semanticLabel: l10n.boardDescription(
                    game.status.headline(l10n),
                    game.position.board.inWords(l10n),
                  ),
                  onMove: game.status is GameOngoing ? controller.play : null,
                ),
                controls: OpeningControls(state, controller, group: group),
                moves: ListView(
                  padding: const EdgeInsets.only(bottom: 24),
                  children: [
                    _SideChoice(group),
                    filters,
                    _Played(group),
                    LearnAs(game),
                    if (book != null) ...[
                      _Title(l10n.whatOthersPlay),
                      BookMoves(
                        position: game.position,
                        moves: book[game.position]?.moves ?? const [],
                        onSelected: controller.play,
                      ),
                    ],
                    for (final account in ref.watch(accountsProvider(group))) _MoreGames(account),
                  ],
                ),
                minMovesHeight: 180,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    ),
  );
}

class _Header extends ConsumerWidget {
  const _Header(this.group, {required this.opening, required this.parent});

  final GameGroup group;
  final String? opening;
  final String parent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = ref.watch(groupNameProvider(group));
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          IconButton(
            onPressed: () => context.go(parent),
            tooltip: l10n.back,
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name == null ? l10n.whatYouPlay : l10n.whatSomebodyPlays(name),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  opening ?? l10n.startPosition,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Somebody plays other openings as White than as Black, so the page is about one of them at a time.
class _SideChoice extends ConsumerWidget {
  const _SideChoice(this.group);

  final GameGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: SegmentedButton<Side>(
        segments: [
          ButtonSegment(value: Side.white, label: Text(l10n.asWhite)),
          ButtonSegment(value: Side.black, label: Text(l10n.asBlack)),
        ],
        selected: {ref.watch(playedSideProvider(group))},
        onSelectionChanged: (choice) {
          final side = choice.single;
          ref.read(playedSideProvider(group).notifier).select(side);
          final board = ref.read(playedBoardProvider(group).notifier);
          board.open(ref.read(playedBoardProvider(group)).game, orientation: side);
        },
      ),
    );
  }
}

/// The moves in the games of the group, and how those ended.
class _Played extends ConsumerWidget {
  const _Played(this.group);

  final GameGroup group;

  /// With fewer games, a percentage is mostly luck.
  static const _few = 10;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final position = ref.watch(playedBoardProvider(group).select((it) => it.game.position));
    final side = ref.watch(playedSideProvider(group));
    final filter = ref.watch(insightFilterProvider(group));
    final IndexState(:done, :total, :isComplete) = ref.watch(positionIndexProvider);

    final wanted = InsightFilter(side: side, speed: filter.speed, period: filter.period);
    final firstDate = wanted.firstDateAt(ref.read(clockProvider)());
    bool isWanted(PlayedGame game) => wanted.lets(
      side: game.side,
      speed: game.speed,
      date: game.game.playedAt,
      firstDate: firstDate,
    );

    final found = [
      for (final game in ref.watch(
        foundGamesProvider((group: group, position: positionKey(position))),
      ))
        if (isWanted(game.played)) game,
    ];
    final games = found.eachOnce;
    int withResult(String result) =>
        games.where((game) => game.played.game.result == result).length;
    final (white, black) = (withResult('1-0'), withResult('0-1'));
    final name = ref.watch(groupNameProvider(group));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!isComplete)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.readingYourGames(done, total), style: faint),
                const SizedBox(height: 8),
                ExcludeSemantics(child: LinearProgressIndicator(value: done / total)),
              ],
            ),
          ),
        _Title(switch ((name, position.turn == side)) {
          (null, true) => l10n.whatYouPlayed,
          (null, false) => l10n.whatWasPlayedAgainstYou,
          (final name?, true) => l10n.whatSomebodyPlayed(name),
          (final name?, false) => l10n.whatWasPlayedAgainst(name),
        }),
        if (games.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              [
                l10n.recordInWords(
                  side == Side.white ? white : black,
                  withResult('1/2-1/2'),
                  side == Side.white ? black : white,
                ),
                if (games.length < _few) l10n.fewGamesSayLittle,
              ].join('. '),
              style: faint,
            ),
          ),
        ],
        BookMoves(
          position: position,
          moves: found.movesIn(position),
          onSelected: ref.read(playedBoardProvider(group).notifier).play,
          nothing: games.isEmpty ? l10n.noGameWithPosition : l10n.gamesEndHere,
          source: '',
        ),
        if (isComplete && position == Chess.initial && games.length >= _few)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () {
                  final repertoire = Repertoire.ofPlayed(
                    side,
                    (position) => ref
                        .read(foundGamesProvider((group: group, position: positionKey(position))))
                        .where((game) => isWanted(game.played))
                        .movesIn(position),
                  );
                  final own = side == Side.white ? l10n.whiteRepertoire : l10n.blackRepertoire;
                  final id = ref
                      .read(savedRepertoiresProvider.notifier)
                      .add(name == null ? own : '$own: $name', repertoire);
                  context.go('/training/repertoire/$id');
                },
                icon: const Icon(Icons.checklist),
                label: Text(l10n.repertoireFromGames),
              ),
            ),
          ),
        if (games.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: () =>
                    ref.read(findGamesProvider)(position, group: group, where: isWanted),
                icon: const Icon(Icons.manage_search),
                label: Text(l10n.showGames(games.length)),
              ),
            ),
          ),
      ],
    );
  }
}

/// Offers to load more games of a player than there are in the library.
class _MoreGames extends ConsumerWidget {
  const _MoreGames(this.player);

  final GamesOfPlayer player;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final GamesOfPlayer(:site, :name) = player;
    final OpeningLoading(:isLoading, :count, :problem, :isAtEnd) = ref.watch(
      openingLoaderProvider(player),
    );
    final loader = ref.read(openingLoaderProvider(player).notifier);
    final loaded = ref.watch(loadedCountProvider(player));
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.moreGamesOf(name, site.title), style: theme.textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            [
              l10n.explainMoreGames,
              if (loaded > 0) l10n.loadedForOpenings(loaded),
              if (isAtEnd && !isLoading) l10n.noOlderGames,
            ].join(' '),
            style: faint,
          ),
          if (problem != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Notice.error(switch (problem) {
                OnlineProblem.noSuchPlayer => l10n.noSuchPlayer(name, site.title),
                OnlineProblem.notConnected => l10n.notConnected(site.title),
                OnlineProblem.tooManyRequests => l10n.tooManyRequests(site.title),
                OnlineProblem.siteFailed => l10n.siteFailed(site.title),
              }),
            ),
          const SizedBox(height: 8),
          if (isLoading) ...[
            Semantics(liveRegion: true, child: Text(l10n.loadedSoFar(count))),
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: loader.stop, child: Text(l10n.stopLoading)),
          ] else
            OutlinedButton.icon(
              onPressed: () => unawaited(loader.load()),
              icon: const Icon(Icons.download),
              label: Text(isAtEnd ? l10n.refresh : l10n.loadMoreGames),
            ),
        ],
      ),
    );
  }
}
