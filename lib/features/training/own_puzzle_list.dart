import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/features/training/own_puzzle_words.dart';
import 'package:rooklab/features/training/puzzle_search.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/own_puzzles/own_puzzle.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/own_puzzles/puzzle_finder.dart';
import 'package:rooklab/training/training.dart';

export 'package:rooklab/features/training/own_puzzle_words.dart' show PuzzleLane;

/// The puzzles from the games of one player: those that wait for a decision, and those to train.
class OwnPuzzleList extends ConsumerWidget {
  const OwnPuzzleList(this.group, {super.key, this.shown});

  final GameGroup group;

  /// Null for whatever there is something to do in.
  final PuzzleLane? shown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final player = ref
        .watch(puzzlePlayersProvider)
        .where((player) => player.group == group)
        .firstOrNull;
    final puzzles = player?.puzzles ?? const <OwnPuzzle>[];
    List<OwnPuzzle> inLane(PuzzleLane lane) => puzzles.having(lane.status);
    final lane =
        shown ??
        (inLane(PuzzleLane.review).isEmpty && inLane(PuzzleLane.published).isNotEmpty
            ? PuzzleLane.published
            : PuzzleLane.review);

    return DefaultTabController(
      // Another lane comes with another address.
      key: ValueKey(lane == PuzzleLane.published),
      length: 2,
      initialIndex: lane == PuzzleLane.published ? 1 : 0,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            onPressed: () => context.go(ownPuzzlesLocation),
            tooltip: l10n.backToPlayers,
            icon: const Icon(Icons.arrow_back),
          ),
          title: Text(group.title(l10n)),
          bottom: TabBar(
            onTap: (index) => context.go(
              group.laneLocation(index == 0 ? PuzzleLane.review : PuzzleLane.published),
            ),
            tabs: [
              for (final (label, lane) in [
                (l10n.moderateTab, PuzzleLane.review),
                (l10n.publishedTab, PuzzleLane.published),
              ])
                Tab(text: l10n.tabWithCount(label, inLane(lane).length)),
            ],
          ),
        ),
        body: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: _Lane(
              group,
              lane,
              puzzles: inLane(lane),
              blocked: inLane(PuzzleLane.blocked).length,
              hasPuzzles: puzzles.isNotEmpty,
            ),
          ),
        ),
      ),
    );
  }
}

class _Lane extends ConsumerWidget {
  const _Lane(
    this.group,
    this.lane, {
    required this.puzzles,
    required this.blocked,
    required this.hasPuzzles,
  });

  final GameGroup group;
  final PuzzleLane lane;
  final List<OwnPuzzle> puzzles;

  /// How many are blocked.
  final int blocked;

  /// Whether there are any in one of the lanes.
  final bool hasPuzzles;

  static const _minTileWidth = 150.0;
  static const _gap = 12.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final results = ref.watch(trainingProvider.select((state) => state.ownPuzzles));
    final solved = puzzles.where((puzzle) => results[puzzle.id] ?? false).length;
    // What was solved goes to the end, but otherwise the best stay at the front.
    final sorted = lane == PuzzleLane.published
        ? [
            ...puzzles.where((puzzle) => !(results[puzzle.id] ?? false)),
            ...puzzles.where((puzzle) => results[puzzle.id] ?? false),
          ]
        : puzzles;
    final faint = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

    final link = switch (lane) {
      PuzzleLane.review when blocked > 0 => TextButton(
        onPressed: () => context.go(group.laneLocation(PuzzleLane.blocked)),
        child: Text(l10n.showBlocked(blocked)),
      ),
      PuzzleLane.blocked => TextButton(
        onPressed: () => context.go(group.laneLocation(PuzzleLane.review)),
        child: Text(l10n.backToReview),
      ),
      _ => null,
    };

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth - 32;
        final columns = math.max(2, (width + _gap) ~/ (_minTileWidth + _gap));
        final tileWidth = (width - (columns - 1) * _gap) / columns;
        return CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: PuzzleSearch()),
            if (sorted.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: _Nothing(lane, hasPuzzles: hasPuzzles, link: link),
              )
            else ...[
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 16,
                    runSpacing: 4,
                    children: [
                      Text(switch (lane) {
                        PuzzleLane.review => l10n.aboutModerating,
                        PuzzleLane.published => l10n.publishedSolved(solved, sorted.length),
                        PuzzleLane.blocked => l10n.aboutBlocked,
                      }, style: faint),
                      if (lane == PuzzleLane.published)
                        FilledButton(
                          onPressed: () => context.go(group.locationOf(sorted.first, lane)),
                          child: Text(l10n.trainPublished),
                        ),
                      ?link,
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverList.builder(
                  itemCount: (sorted.length / columns).ceil(),
                  itemBuilder: (context, row) => Padding(
                    padding: const EdgeInsets.only(bottom: _gap),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: _gap,
                      children: [
                        for (final puzzle in sorted.skip(row * columns).take(columns))
                          _Tile(
                            puzzle,
                            width: tileWidth,
                            isSolved: results[puzzle.id],
                            onTap: () => context.go(group.locationOf(puzzle, lane)),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Says why there is no puzzle, and what to do about it.
class _Nothing extends ConsumerWidget {
  const _Nothing(this.lane, {required this.hasPuzzles, required this.link});

  final PuzzleLane lane;
  final bool hasPuzzles;
  final Widget? link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isSearched = ref.watch(puzzleFinderProvider).open.isEmpty;
    return switch (lane) {
      PuzzleLane.published => TrainingMessage(
        l10n.nothingPublished,
        icon: Icons.extension_outlined,
      ),
      PuzzleLane.blocked => TrainingMessage(l10n.nothingBlocked, action: link),
      PuzzleLane.review when hasPuzzles => TrainingMessage(l10n.nothingToModerate, action: link),
      PuzzleLane.review => TrainingMessage(
        isSearched ? l10n.noPuzzlesFound : l10n.notSearchedYet,
        icon: Icons.lightbulb_outline,
      ),
    };
  }
}

/// The position of a puzzle, seen by whoever has to move.
class _Tile extends ConsumerWidget {
  const _Tile(this.puzzle, {required this.width, required this.isSolved, required this.onTap});

  final OwnPuzzle puzzle;
  final double width;

  /// Null if it was not tried yet.
  final bool? isSolved;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final game = puzzle.gameIn(ref.watch(gameLibraryProvider), l10n);
    final difficulty = puzzle.difficulty.label(l10n);
    return Semantics(
      button: true,
      label: [
        l10n.ownPuzzleTile(puzzle.side.name, difficulty, game),
        if (isSolved case final isSolved?) isSolved ? l10n.puzzleSolvedLast : l10n.puzzleFailedLast,
      ].join(', '),
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: SizedBox(
          width: width,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              MiniBoard(fen: puzzle.fen, size: width, orientation: puzzle.side),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(child: Text(difficulty, style: theme.textTheme.labelLarge)),
                  if (isSolved case final isSolved?)
                    Icon(
                      isSolved ? Icons.check_circle : Icons.replay,
                      size: 18,
                      color: isSolved ? colors.goodMove : colors.onSurfaceVariant,
                    ),
                ],
              ),
              Text(
                game,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
