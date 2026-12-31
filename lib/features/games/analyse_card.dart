import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/features/games/add_games.dart';
import 'package:rooklab/features/games/player_entries.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';

/// Analyses games of a player. Those that are only on the site so far come into the library first. Returns the
/// identifiers of these.
final analyseEntriesProvider = Provider<Future<List<String>> Function(Iterable<PlayerEntry>)>(
  (ref) => (entries) async {
    ref.read(gameAnalyserProvider.notifier).analyse([
      for (final PlayerEntry(:row) in entries)
        if (row != null && !row.isAnalysed) row.id,
    ]);
    // By the name of the user in them, if they are theirs.
    final online = <String?, List<OnlineGame>>{};
    for (final PlayerEntry(:row, online: game, :account) in entries) {
      if (row != null || game == null || account == null) continue;
      final isUser = ref.read(playersProvider).find(account.site, account.name)?.isUser ?? false;
      (online[isUser ? account.name : null] ??= []).add(game);
    }
    return [
      for (final MapEntry(key: userName, value: games) in online.entries)
        ...await ref.read(addGamesProvider)(games, userName: userName),
    ];
  },
);

/// How many of [entries] have not been analysed, and are not about to be.
List<PlayerEntry> openAmong(List<PlayerEntry> entries, Set<String> waiting) => [
  for (final entry in entries)
    if (entry.row case final row when row == null || !row.isAnalysed && !waiting.contains(row.id))
      entry,
];

/// Offers to analyse the latest games that have not been, and says how far that is. Takes no room if there is nothing
/// to do.
class AnalyseCard extends ConsumerWidget {
  const AnalyseCard(this.entries, {super.key, this.padding = const EdgeInsets.only(top: 12)});

  /// The games that it is about, the latest first.
  final List<PlayerEntry> entries;

  final EdgeInsets padding;

  /// Twice as many as it takes to say something, because some may be of no use.
  static const _most = 20;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final waiting = ref.watch(gameAnalyserProvider.select((it) => it.waiting)).toSet();
    final hasFailed = ref.watch(gameAnalyserProvider.select((it) => it.failed)) != null;
    final open = openAmong(entries, waiting);
    final problem = !hasFailed
        ? null
        : ref.watch(isReadyProvider(Download.stockfish))
        ? l10n.analysisFailed
        : l10n.needsStockfish;
    if (waiting.isEmpty && open.isEmpty && problem == null) return const SizedBox();
    return Padding(
      padding: padding,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (waiting.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 8, 8, 8),
                  child: Text(
                    l10n.analysingGames(waiting.length),
                    style: theme.textTheme.titleSmall,
                  ),
                )
              else if (open.isNotEmpty)
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(l10n.gamesNotAnalysed(open.length), style: theme.textTheme.titleSmall),
                    FilledButton.tonal(
                      onPressed: () =>
                          unawaited(ref.read(analyseEntriesProvider)(open.take(_most).toList())),
                      child: Text(open.length <= _most ? l10n.analyse : l10n.analyseLatest(_most)),
                    ),
                  ],
                ),
              if (problem != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(0, 0, 8, 8),
                  child: Notice.warning(problem),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
