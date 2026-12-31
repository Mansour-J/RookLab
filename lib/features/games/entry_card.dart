import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/games/game_card.dart';
import 'package:rooklab/features/games/player_entries.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/notation/date_words.dart';
import 'package:rooklab/notation/game_speed_words.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

/// The last position of a game in the library, which is only read when it comes into sight.
final _endInLibraryProvider = Provider.family<GameEnd?, String>(
  (ref, id) => switch (ref.read(gameLibraryProvider.notifier).pgnOf(id)) {
    final pgn? => endOf(pgn),
    null => null,
  },
);

/// Reading a game takes a few milliseconds, which adds up while a list is scrolled.
final _endsOnline = Expando<({GameEnd? end})>();

/// The last position of the game that [entry] is about. Null if it cannot be read.
GameEnd? endOfEntry(WidgetRef ref, PlayerEntry entry) => switch (entry) {
  PlayerEntry(:final row?) => ref.watch(_endInLibraryProvider(row.id)),
  PlayerEntry(:final online) => (_endsOnline[online!] ??= (end: endOf(online.pgn))).end,
};

/// A game in the list of a player, with what the analysis has found, or how far it is.
class EntryCard extends ConsumerWidget {
  const EntryCard(
    this.entry, {
    super.key,
    required this.mistakes,
    this.hasDate = false,
    this.isChosen,
    required this.onTap,
    this.onLongPress,
  });

  final PlayerEntry entry;

  /// How many moves of the player were mistakes. Null if that is not known.
  final int? mistakes;

  /// Whether it says when the game was played. The list may do that.
  final bool hasDate;

  /// See [GameCard.isChosen].
  final bool? isChosen;

  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final PlayerEntry(:row, :online, :side) = entry;
    final progress = row == null
        ? null
        : ref.watch(gameAnalyserProvider.select((it) => it.progressOf(row.id)));
    // Of the player, or else of both.
    final accuracies = [
      if (side != Side.black) ?row?.whiteAccuracy,
      if (side != Side.white) ?row?.blackAccuracy,
    ].map((it) => '${it.round()}');

    List<String> details({bool isSpoken = false}) => [
      ?entry.speed?.label(l10n),
      if (hasDate) ?dateInWords(l10n, entry.date, now: ref.read(clockProvider)()),
      if (progress != null)
        progress == 0 ? l10n.waitingForEngine : l10n.analysingGame((progress * 100).floor())
      else if (row == null || !row.isAnalysed)
        l10n.notAnalysed
      else ...[
        if (accuracies.isNotEmpty)
          isSpoken
              ? accuracies.map(l10n.spokenAccuracy).join(', ')
              : accuracies.map(l10n.accuracyOf).join(' – '),
        if (mistakes case final mistakes?) l10n.mistakesFound(mistakes),
      ],
      // The sites call every game something like "Rated blitz game".
      if (GameSite.ofLink(row?.link) == null) ?row?.event,
    ];

    return GameCard(
      end: endOfEntry(ref, entry),
      white: (name: online?.white.name ?? row?.white ?? l10n.white, rating: online?.white.rating),
      black: (name: online?.black.name ?? row?.black ?? l10n.black, rating: online?.black.rating),
      result: entry.result,
      side: side,
      details: details().join(' · '),
      spokenDetails: details(isSpoken: true).join(', '),
      progress: progress,
      isChosen: isChosen,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}
