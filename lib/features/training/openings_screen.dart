import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/chessboard/open_on_board.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/training/book_moves.dart';
import 'package:rooklab/features/training/opening_search.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/position_words.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/training.dart';

/// What the explorer shows. It is still there when the user comes back from another screen.
final explorerProvider = NotifierProvider<ExplorerController, ({Game game, Side orientation})>(
  ExplorerController.new,
);

class ExplorerController extends Notifier<({Game game, Side orientation})> {
  @override
  ({Game game, Side orientation}) build() => (game: Game(), orientation: Side.white);

  void open(Game game, {Side? orientation}) =>
      state = (game: game, orientation: orientation ?? state.orientation);

  void play(Move move) => open(state.game.play(move));
  void back() => open(state.game.back());
  void forward() => open(state.game.forward());
  void toStart() => open(state.game.toStart());
  void flip() => open(state.game, orientation: state.orientation.opposite);
}

/// Shows which moves people play in the opening, and how those games end.
class OpeningsScreen extends ConsumerWidget {
  const OpeningsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final (:game, :orientation) = ref.watch(explorerProvider);
    final controller = ref.read(explorerProvider.notifier);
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
                header: _Header(game: game, book: book),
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
                controls: _Controls(game),
                moves: book == null
                    ? const SizedBox()
                    : ListView(
                        padding: const EdgeInsets.only(bottom: 16),
                        children: [
                          _LearnAs(game),
                          BookMoves(
                            position: game.position,
                            moves: book[game.position]?.moves ?? const [],
                            onSelected: controller.play,
                          ),
                          const Divider(),
                          _Lines(book),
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

class _Header extends ConsumerWidget {
  const _Header({required this.game, required this.book});

  final Game game;
  final OpeningBook? book;

  Future<void> _search(BuildContext context, WidgetRef ref) async {
    final opening = await showOpeningSearch(context, book!);
    if (opening != null) ref.read(explorerProvider.notifier).open(opening.game);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final name = book?.nameOf(game);
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          IconButton(
            onPressed: () => context.go('/training'),
            tooltip: l10n.backToTraining,
            icon: const Icon(Icons.arrow_back),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name?.name ?? l10n.explorer,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                Text(
                  name?.eco ?? l10n.startPosition,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: book == null ? null : () => _search(context, ref),
            tooltip: l10n.searchOpenings,
            icon: const Icon(Icons.search),
          ),
        ],
      ),
    );
  }
}

void _learn(BuildContext context, WidgetRef ref, OpeningLine line, LearnWay way) {
  ref.read(trainingProvider.notifier).addOpening(line);
  ref.read(countProvider)(Event.openingLearn(way));
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).openingAdded)));
}

/// Adds the line on the board to those that the user is learning.
class _LearnAs extends ConsumerWidget {
  const _LearnAs(this.game);

  final Game game;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sides = [
      (OpeningLine.of(game, Side.white), l10n.white, l10n.trainAsWhite),
      (OpeningLine.of(game, Side.black), l10n.black, l10n.trainAsBlack),
    ];
    if (sides.every((it) => it.$1 == null)) return const SizedBox();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        spacing: 8,
        children: [
          Expanded(child: Text(l10n.learnLineAs)),
          for (final (line, label, words) in sides)
            FilledButton.tonal(
              onPressed: line == null ? null : () => _learn(context, ref, line, LearnWay.button),
              child: Text(label, semanticsLabel: words),
            ),
        ],
      ),
    );
  }
}

class _Controls extends ConsumerWidget {
  const _Controls(this.game);

  final Game game;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(explorerProvider.notifier);
    final Game(:isAtStart, :isAtEnd) = game;
    return Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final (icon, label, action) in [
            (Icons.first_page, l10n.firstPosition, isAtStart ? null : controller.toStart),
            (Icons.chevron_left, l10n.previousMove, isAtStart ? null : controller.back),
            (Icons.chevron_right, l10n.nextMove, isAtEnd ? null : controller.forward),
            (Icons.swap_vert, l10n.flipBoard, controller.flip),
          ])
            Expanded(
              child: IconButton(onPressed: action, tooltip: label, icon: Icon(icon)),
            ),
          Expanded(
            child: MenuAnchor(
              menuChildren: [
                for (final (line, label) in [
                  (OpeningLine.of(game, Side.white), l10n.trainAsWhite),
                  (OpeningLine.of(game, Side.black), l10n.trainAsBlack),
                ])
                  AsButton(
                    child: MenuItemButton(
                      onPressed: line == null
                          ? null
                          : () => _learn(context, ref, line, LearnWay.menu),
                      leadingIcon: const Icon(Icons.school_outlined),
                      child: Text(label),
                    ),
                  ),
                AsButton(
                  child: MenuItemButton(
                    onPressed: () =>
                        ref.read(openOnBoardProvider)(game, ref.read(explorerProvider).orientation),
                    leadingIcon: const Icon(Icons.grid_on),
                    child: Text(l10n.openOnBoard),
                  ),
                ),
              ],
              builder: (context, menu, _) => IconButton(
                onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                tooltip: l10n.moreActions,
                icon: const Icon(Icons.more_vert),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The openings that the user is learning.
class _Lines extends ConsumerWidget {
  const _Lines(this.book);

  final OpeningBook book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(trainingProvider);
    final reviews = state.reviews(TrainingKind.opening);
    final due = state.due(TrainingKind.opening);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(child: Text(l10n.learningLines, style: theme.textTheme.titleSmall)),
              const SizedBox(width: 12),
              if (due.isNotEmpty)
                FilledButton(
                  onPressed: () => context.go('/training/openings/repeat'),
                  child: Text('${l10n.practiseOpenings} (${due.length})'),
                ),
            ],
          ),
        ),
        if (reviews.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              l10n.noLinesYet,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        for (final review in reviews)
          if (OpeningLine.parse(review.item) case final line)
            _Line(
              line: line,
              name: book.nameOf(Opening.gameOf(line.moves))?.name ?? line.moves,
              status: switch (review.dueAt) {
                null => l10n.lineKnown,
                _ when due.contains(review) => l10n.dueNow,
                _ => null,
              },
            ),
      ],
    );
  }
}

class _Line extends ConsumerWidget {
  const _Line({required this.line, required this.name, required this.status});

  final OpeningLine line;
  final String name;
  final String? status;

  void _remove(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final restore = ref.read(trainingProvider.notifier).removeOpening(line);
    final count = ref.read(countProvider);
    count(Event.itemRemove(Item.opening));
    showWithUndo(
      context,
      l10n.openingRemoved,
      label: l10n.undo,
      onUndo: () {
        restore();
        count(Event.changeUndo(Item.opening));
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      title: Text(name),
      subtitle: Text(
        [line.side == Side.white ? l10n.learningAsWhite : l10n.learningAsBlack, ?status].join(', '),
      ),
      trailing: IconButton(
        onPressed: () => _remove(context, ref),
        tooltip: l10n.stopLearning,
        icon: const Icon(Icons.close),
      ),
      onTap: () => ref
          .read(explorerProvider.notifier)
          .open(Opening.gameOf(line.moves), orientation: line.side),
    );
  }
}
