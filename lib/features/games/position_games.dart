import 'dart:async';

import 'package:dartchess/dartchess.dart' show Position;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chess/position_key.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/games/game_card.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/open_report.dart';
import 'package:rooklab/library/played_games.dart';
import 'package:rooklab/library/position_index.dart';
import 'package:rooklab/notation/date_words.dart';
import 'package:rooklab/notation/game_speed_words.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/day_here.dart';
import 'package:rooklab/storage/position_table.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

/// Shows the games in which [position] occurred. See `FindGames`.
Future<void> showPositionGames(
  BuildContext context,
  Position position, {
  GameGroup? group,
  bool Function(PlayedGame game)? where,
}) => showDialog<void>(
  context: context,
  builder: (context) => _PositionGames(position, group: group, where: where),
);

class _PositionGames extends ConsumerWidget {
  const _PositionGames(this.position, {required this.group, required this.where});

  final Position position;
  final GameGroup? group;
  final bool Function(PlayedGame game)? where;

  /// Opens the report where the position occurred. A game that was only loaded for its opening is kept from now on,
  /// like any other that the user opens.
  void _open(BuildContext context, WidgetRef ref, FoundGame found) {
    final (:played, :ply, move: _) = found;
    var id = played.game.id;
    if (id == null) {
      final pgn = ref.read(positionStoreProvider).table.readPgn(played.game.key);
      if (pgn == null) return;
      final library = ref.read(gameLibraryProvider.notifier);
      final site = played.site;
      final isUser = ref
          .read(playersProvider)
          .any(
            (it) => it.isUser && it.site == site?.name && it.name.toLowerCase() == _ownName(played),
          );
      final [(id: added, isNew: _)] = library.add(
        [readGame(pgn).game],
        matchLinks: true,
        userName: isUser ? _ownName(played) : null,
      );
      id = added;
      if (!library.row(id)!.isAnalysed) ref.read(gameAnalyserProvider.notifier).analyse([id]);
    }
    final openReport = ref.read(openReportProvider);
    Navigator.pop(context);
    openReport(id, ply: ply);
  }

  static String? _ownName(PlayedGame played) => switch (played.side?.name) {
    'white' => played.game.white,
    'black' => played.game.black,
    _ => null,
  }?.toLowerCase();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final index = ref.watch(positionIndexProvider);
    final found = [
      for (final found in ref.watch(
        foundGamesProvider((group: group, position: positionKey(position))),
      ))
        if (where?.call(found.played) ?? true) found,
    ].eachOnce;
    return Dialog(
      // The cards are made for the background of a page.
      backgroundColor: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: AppTheme.cardRadius,
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 760),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                children: [
                  ExcludeSemantics(child: MiniBoard(fen: position.fen, size: 64)),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(l10n.gamesWithPosition, style: theme.textTheme.titleMedium),
                        ),
                        if (found.isNotEmpty) Text(l10n.gameCount(found.length)),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    tooltip: l10n.close,
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            if (!index.isComplete)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(l10n.readingYourGames(index.done, index.total)),
              ),
            Expanded(
              child: found.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(l10n.noGameWithPosition, textAlign: TextAlign.center),
                      ),
                    )
                  : ListView.builder(
                      itemCount: found.length,
                      itemBuilder: (context, index) => _Card(
                        found[index],
                        key: ValueKey(found[index].played.game.key),
                        onTap: () => _open(context, ref, found[index]),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The last position of a game in the index, which is only read when it comes into sight.
final _endProvider = Provider.autoDispose.family<GameEnd?, ({int key, String? id})>((ref, game) {
  final pgn = game.id == null
      ? ref.watch(positionStoreProvider).table.readPgn(game.key)
      : ref.read(gameLibraryProvider.notifier).pgnOf(game.id!);
  return pgn == null ? null : endOf(pgn);
});

class _Card extends ConsumerWidget {
  const _Card(this.found, {super.key, required this.onTap});

  final FoundGame found;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final (:played, :ply, move: _) = found;
    final game = played.game;
    return GameCard(
      end: ref.watch(_endProvider((key: game.key, id: game.id))),
      white: (name: game.white ?? l10n.white, rating: game.whiteRating),
      black: (name: game.black ?? l10n.black, rating: game.blackRating),
      result: game.result,
      side: played.side,
      details: [
        ?played.speed?.label(l10n),
        ?dateInWords(l10n, dayHere(game.playedAt), now: ref.read(clockProvider)()),
        if (ply > 0) l10n.afterMoves((ply + 1) ~/ 2),
      ].join(' · '),
      onTap: onTap,
    );
  }
}
