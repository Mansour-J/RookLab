import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/features/games/game_card.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/game_table.dart';

/// The last position of a game in the library, which is only read when it comes into sight.
final _endProvider = Provider.family<GameEnd?, String>(
  (ref, id) => switch (ref.read(gameLibraryProvider.notifier).pgnOf(id)) {
    final pgn? => endOf(pgn),
    null => null,
  },
);

/// A game that the user keeps, with how far its analysis is.
class LibraryGameCard extends ConsumerWidget {
  const LibraryGameCard(
    this.game, {
    super.key,
    required this.side,
    this.online,
    required this.onTap,
  });

  final GameRow game;

  /// The side that the list is about.
  final Side? side;

  /// What the site says about the game, if it has been asked.
  final OnlineGame? online;

  final VoidCallback onTap;

  void _delete(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final library = ref.read(gameLibraryProvider.notifier);
    ref.read(gameAnalyserProvider.notifier).cancel(game.id);
    final deleted = library.delete(game.id);
    if (deleted == null) return;
    final count = ref.read(countProvider);
    count(Event.itemRemove(Item.game));
    showWithUndo(
      context,
      l10n.gameDeleted,
      label: l10n.undo,
      onUndo: () {
        library.restore(deleted);
        count(Event.changeUndo(Item.game));
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final progress = ref.watch(gameAnalyserProvider.select((it) => it.progressOf(game.id)));
    // The sites call every game something like "Rated blitz game".
    final occasion = {
      if (GameSite.ofLink(game.link) == null) 'Event': ?game.event,
      'Date': ?game.date,
    }.occasion(l10n);
    // A move of each side counts as one, as players do.
    final moves = l10n.numberOfMoves((game.moves + 1) ~/ 2);

    return GameCard(
      end: ref.watch(_endProvider(game.id)),
      white: (
        name: game.white ?? l10n.white,
        rating: online?.white.rating,
        accuracy: game.whiteAccuracy,
      ),
      black: (
        name: game.black ?? l10n.black,
        rating: online?.black.rating,
        accuracy: game.blackAccuracy,
      ),
      result: game.result,
      side: side,
      speed: GameSpeed.of(game.timeControl),
      details: [?occasion, moves].join(' · '),
      onTap: onTap,
      below: progress != null
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 6),
                Text(
                  progress == 0
                      ? l10n.waitingForEngine
                      : l10n.analysingGame((progress * 100).floor()),
                  style: faint,
                ),
                const SizedBox(height: 4),
                ExcludeSemantics(child: LinearProgressIndicator(value: progress)),
              ],
            )
          : game.isAnalysed
          ? null
          : Text(l10n.notAnalysed, style: faint),
      trailing: MenuAnchor(
        menuChildren: [
          if (!game.isAnalysed && progress == null)
            AsButton(
              child: MenuItemButton(
                onPressed: () => ref.read(gameAnalyserProvider.notifier).analyse([game.id]),
                leadingIcon: const Icon(Icons.query_stats),
                child: Text(l10n.analyse),
              ),
            ),
          AsButton(
            child: MenuItemButton(
              onPressed: () => _delete(context, ref),
              leadingIcon: const Icon(Icons.delete_outline),
              child: Text(l10n.deleteGame),
            ),
          ),
        ],
        builder: (context, menu, _) => IconButton(
          onPressed: () => menu.isOpen ? menu.close() : menu.open(),
          tooltip: l10n.moreActions,
          icon: const Icon(Icons.more_vert),
        ),
      ),
    );
  }
}
