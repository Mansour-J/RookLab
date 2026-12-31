import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_outcome.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/picture_card.dart';
import 'package:rooklab/features/games/analyse_card.dart';
import 'package:rooklab/features/games/entry_card.dart';
import 'package:rooklab/features/games/player_entries.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/notation/date_words.dart';
import 'package:rooklab/notation/game_speed_words.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

/// The last game of the user, one tap from its report.
class LastGameCard extends ConsumerWidget {
  const LastGameCard({
    super.key,
    required this.isLoading,
    required this.isUnanswered,
    required this.locationOf,
    required this.allGames,
  });

  /// Whether a site is being asked. Until it has answered, an empty card keeps the place of the game.
  final bool isLoading;

  /// Whether a site has not answered. Then nobody knows whether there are games.
  final bool isUnanswered;

  /// The address of the report on a game.
  final String Function(String id) locationOf;

  /// The address of all games.
  final String allGames;

  static const _boardSize = 88.0;

  Future<void> _open(BuildContext context, WidgetRef ref, PlayerEntry entry) async {
    final messages = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    final added = await ref.read(analyseEntriesProvider)([entry]);
    if (!context.mounted) return;
    if (entry.row?.id ?? added.firstOrNull case final id?) {
      context.go(locationOf(id));
    } else {
      messages
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.gameNotReadable)));
    }
  }

  static String _titleOf(PlayerEntry entry, AppLocalizations l10n) {
    final PlayerEntry(:online, :row, :side) = entry;
    final white = online?.white.name ?? row?.white ?? l10n.white;
    final black = online?.black.name ?? row?.black ?? l10n.black;
    final other = side == Side.black ? white : black;
    return switch (entry.outcome) {
      GameOutcome.won => l10n.wonAgainst(other),
      GameOutcome.lost => l10n.lostTo(other),
      GameOutcome.drawn => l10n.drewWith(other),
      null => l10n.playedAgainst(other),
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final entry = ref.watch(
      playerEntriesProvider(const UserGames()).select((it) => it.firstOrNull),
    );
    if (entry == null) {
      return PictureCard(
        picture: const SizedBox.square(dimension: _boardSize, child: EmptyBoard()),
        label: l10n.yourLastGame,
        title: isLoading
            ? l10n.lookingForGames
            : isUnanswered
            ? l10n.gamesNotLoaded
            : l10n.noGamesThere,
        titleSize: 18,
        button: FilledButton.tonal(onPressed: null, child: Text(l10n.seeWhereItTurned)),
      );
    }
    final progress = switch (entry.row) {
      final row? => ref.watch(gameAnalyserProvider.select((it) => it.progressOf(row.id))),
      null => null,
    };
    return PictureCard(
      picture: SizedBox.square(
        dimension: _boardSize,
        child: switch (endOfEntry(ref, entry)) {
          (:final fen, :final lastMove) => MiniBoard(
            fen: fen,
            lastMove: lastMove,
            size: _boardSize,
            orientation: entry.side ?? Side.white,
          ),
          null => const EmptyBoard(),
        },
      ),
      label: l10n.yourLastGame,
      title: _titleOf(entry, l10n),
      titleSize: 18,
      text: [
        ?entry.speed?.label(l10n),
        ?dateInWords(l10n, entry.date, now: ref.read(clockProvider)()),
        if (progress != null)
          progress == 0 ? l10n.waitingForEngine : l10n.analysingGame((progress * 100).floor()),
      ].join(' · '),
      button: FilledButton.tonal(
        onPressed: () => unawaited(_open(context, ref, entry)),
        child: Text(
          (entry.row?.isAnalysed ?? false) || progress != null
              ? l10n.seeWhereItTurned
              : l10n.analyseLastGame,
        ),
      ),
      second: TextButton(onPressed: () => context.go(allGames), child: Text(l10n.allGames)),
    );
  }
}
