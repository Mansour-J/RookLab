import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/features/openings/book_moves.dart';
import 'package:rooklab/features/openings/opening_board.dart';
import 'package:rooklab/features/openings/opening_page.dart';
import 'package:rooklab/features/openings/opening_search.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/training.dart';

/// What the explorer shows. It is still there when the user comes back from another screen.
final explorerProvider = NotifierProvider<OpeningBoard, OpeningBoardState>(OpeningBoard.new);

/// Shows which moves people play in the opening, and how those games end.
class OpeningsScreen extends ConsumerWidget {
  const OpeningsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final game = ref.watch(explorerProvider.select((it) => it.game));
    final controller = ref.read(explorerProvider.notifier);
    final book = ref.watch(openingBookProvider).value;

    return OpeningPage(
      explorerProvider,
      header: _Header(game: game, book: book),
      controls: OpeningControls(explorerProvider),
      moves: book == null
          ? const SizedBox()
          : ListView(
              padding: const EdgeInsets.only(bottom: 16),
              children: [
                LearnAs(game),
                BookMoves(
                  position: game.position,
                  moves: book[game.position]?.moves ?? const [],
                  onSelected: controller.play,
                ),
                const Divider(),
                _Lines(book),
              ],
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
