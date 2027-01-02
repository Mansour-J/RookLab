import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/features/training/own_puzzle_words.dart';
import 'package:rooklab/features/training/puzzle_search.dart';
import 'package:rooklab/features/training/puzzles_on_paper.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/own_puzzles/own_puzzle.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/own_puzzles/puzzle_finder.dart';
import 'package:rooklab/sheets/open_sheet.dart';
import 'package:rooklab/training/training.dart';

export 'package:rooklab/features/training/own_puzzle_words.dart' show PuzzleLane;

/// The puzzles from the games of one player: those to train, and those that are left out.
class OwnPuzzleList extends ConsumerWidget {
  const OwnPuzzleList(this.group, {super.key, this.lane = PuzzleLane.training});

  final GameGroup group;

  final PuzzleLane lane;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final player = ref
        .watch(puzzlePlayersProvider)
        .where((player) => player.group == group)
        .firstOrNull;
    final puzzles = player?.puzzles ?? const <OwnPuzzle>[];

    return DefaultTabController(
      // Another lane comes with another address.
      key: ValueKey(lane),
      length: PuzzleLane.values.length,
      initialIndex: lane.index,
      child: PageFrame(
        leading: IconButton(
          onPressed: () => context.go(ownPuzzlesLocation),
          tooltip: l10n.backToPuzzlePlayers,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(group.title(l10n)),
        actions: [
          if (puzzles.inLane(lane).isNotEmpty)
            MoreMenu([
              (
                icon: Icons.print_outlined,
                label: l10n.sheetMake,
                onPressed: () => ref.read(openSheetProvider)(
                  puzzles.inLane(lane).onPaper(ref.read(gameLibraryProvider.notifier)),
                  title: group.title(l10n),
                ),
              ),
            ]),
        ],
        top: TabBar(
          onTap: (index) => context.go(group.laneLocation(PuzzleLane.values[index])),
          tabs: [
            for (final lane in PuzzleLane.values)
              Tab(
                text: l10n.tabWithCount(switch (lane) {
                  PuzzleLane.training => l10n.puzzles,
                  PuzzleLane.leftOut => l10n.puzzleBlocked,
                }, puzzles.inLane(lane).length),
              ),
          ],
        ),
        body: _Lane(group, lane, puzzles: puzzles),
      ),
    );
  }
}

class _Lane extends ConsumerWidget {
  const _Lane(this.group, this.lane, {required this.puzzles});

  final GameGroup group;
  final PuzzleLane lane;

  /// In both lanes.
  final List<OwnPuzzle> puzzles;

  static const _minTileWidth = 150.0;
  static const _gap = 12.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final results = ref.watch(trainingProvider.select((state) => state.ownPuzzles));
    final sorted = switch (lane) {
      PuzzleLane.training => puzzles.toTrain(results),
      PuzzleLane.leftOut => puzzles.inLane(lane),
    };
    final faint = Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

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
                child: _Nothing(lane, hasPuzzles: puzzles.isNotEmpty),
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
                        PuzzleLane.training => l10n.publishedSolved(
                          sorted.length - puzzles.unsolved(results),
                          sorted.length,
                        ),
                        PuzzleLane.leftOut => l10n.aboutBlocked,
                      }, style: faint),
                      if (lane == PuzzleLane.training)
                        FilledButton(
                          onPressed: () => context.go(group.locationOf(sorted.first, lane)),
                          child: Text(l10n.trainPublished),
                        ),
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
  const _Nothing(this.lane, {required this.hasPuzzles});

  final PuzzleLane lane;

  /// Whether there are any in the other lane.
  final bool hasPuzzles;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    // Until the games were searched, that is said above, next to the button that does it.
    final isSearched = ref.watch(puzzleFinderProvider).open.isEmpty;
    return switch (lane) {
      PuzzleLane.leftOut => TrainingMessage(l10n.nothingBlocked),
      _ when hasPuzzles => TrainingMessage(l10n.everythingLeftOut),
      _ when isSearched => TrainingMessage(l10n.noPuzzlesFound, icon: Icons.lightbulb_outline),
      _ => const SizedBox(),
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
    final game = puzzle.gameIn(
      ref.watch(gameLibraryProvider),
      l10n,
      now: ref.read(clockProvider)(),
    );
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
