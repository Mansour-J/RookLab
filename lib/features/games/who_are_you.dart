import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/games/add_games.dart';
import 'package:rooklab/features/games/add_player_dialog.dart';
import 'package:rooklab/features/games/claim_player.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/features/games/player_icon.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';

/// The names that occur most often in the games of which nobody has said which side the user played.
final namesInFilesProvider = Provider.autoDispose<List<({String name, int games})>>((ref) {
  final players = ref.watch(knownPlayersProvider);
  final counts = <String, ({String name, int games})>{};
  for (final row in ref.watch(gameLibraryProvider)) {
    // Those of a player are found under that player.
    if (row.userSide != null || players.any((it) => it.sideIn(row) != null)) continue;
    for (final name in {?row.white, ?row.black}) {
      if (!name.contains(_letter)) continue;
      final (name: first, :games) = counts[name.toLowerCase()] ?? (name: name, games: 0);
      counts[name.toLowerCase()] = (name: first, games: games + 1);
    }
  }
  final byCount = counts.values.toList()..sort((a, b) => b.games.compareTo(a.games));
  return byCount.take(_maxNames).toList();
});

/// Unknown players are often called `?`.
final _letter = RegExp(r'\p{L}', unicode: true);
const _maxNames = 5;

/// For a page that says something about the games of the user, and has none: asks who that is, and then offers to
/// analyse some of their games.
class WhoAreYou extends ConsumerWidget {
  const WhoAreYou({super.key});

  /// Twice as many as it takes to say something, because some may be of no use.
  static const _toAnalyse = 20;

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final answer = await showAddPlayerDialog(context, isUser: true, asksWhose: false);
    if (answer == null || !context.mounted) return;
    ref.read(addPlayerProvider)(answer.player, isUser: answer.isUser);
    context.go(groupLocation(answer.player));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final accounts = ref.watch(accountsProvider(const UserGames()));
    final games = ref.watch(groupedGamesProvider(const UserGames()));
    if (accounts.isEmpty && games.isEmpty) {
      return _Choice(onAdd: () => unawaited(_add(context, ref)));
    }

    final waiting = ref.watch(gameAnalyserProvider.select((it) => it.waiting)).toSet();
    if (waiting.isNotEmpty) {
      return Text(l10n.analysingGames(waiting.length), textAlign: TextAlign.center);
    }
    final kept = [
      for (final (:row, side: _) in games)
        if (!row.isAnalysed) row.id,
    ].take(_toAnalyse).toList();
    final links = {for (final (:row, side: _) in games) ?row.link};
    // Only what was loaded already. This page is no reason to ask the sites.
    final online = [
      for (final account in accounts)
        if (ref.watch(playerGamesProvider(account).exists))
          for (final game in ref.watch(playerGamesProvider(account)).games)
            if (!links.contains(game.link)) (account: account, game: game),
    ].take(_toAnalyse - kept.length).toList();
    final count = kept.length + online.length;
    if (count > 0) {
      return FilledButton.icon(
        onPressed: () {
          ref.read(gameAnalyserProvider.notifier).analyse(kept);
          for (final account in accounts) {
            final theirs = [
              for (final it in online)
                if (it.account == account) it.game,
            ];
            if (theirs.isNotEmpty) {
              unawaited(ref.read(addGamesProvider)(theirs, userName: account.name));
            }
          }
        },
        icon: const Icon(Icons.query_stats),
        label: Text(l10n.analyseSomeGames(count)),
      );
    }
    return FilledButton(
      onPressed: () => context.go(accounts.length == 1 ? groupLocation(accounts.single) : '/games'),
      child: Text(
        accounts.length == 1 ? l10n.gamesOf(accounts.single.name) : l10n.destinationGames,
      ),
    );
  }
}

/// The players that the user could be.
class _Choice extends ConsumerWidget {
  const _Choice({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final players = ref.watch(knownPlayersProvider);
    final names = ref.watch(namesInFilesProvider);
    final button = players.isEmpty && names.isEmpty
        ? FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.person_add_alt),
            label: Text(l10n.addYourself),
          )
        : TextButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.person_add_alt),
            label: Text(l10n.noneOfThese),
          );
    if (players.isEmpty && names.isEmpty) return button;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            l10n.whichIsYou,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        const SizedBox(height: 8),
        for (final player in players)
          _Row(
            icon: PlayerIcon(site: player.site, name: player.name, size: 36),
            name: player.name,
            about: player.site.title,
            onTap: () => ref.read(claimPlayerProvider)(player, isUser: true),
          ),
        for (final (:name, :games) in names)
          _Row(
            icon: const Icon(Icons.description_outlined),
            name: name,
            about: l10n.gameCount(games),
            onTap: () {
              // Whatever site the games may be from.
              ref.read(gameLibraryProvider.notifier).setUser(name, linkStart: '');
              ref.read(countProvider)(Event.playerClaim(null));
            },
          ),
        const SizedBox(height: 4),
        Center(child: button),
      ],
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.name, required this.about, required this.onTap});

  final Widget icon;
  final String name;
  final String about;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => AsButton(
    child: Material(
      type: MaterialType.transparency,
      child: ListTile(
        shape: const RoundedRectangleBorder(borderRadius: AppTheme.cardRadius),
        leading: SizedBox.square(dimension: 36, child: Center(child: icon)),
        title: Text(name),
        subtitle: Text(about),
        onTap: () {
          SelectionFeedback.give(context);
          onTap();
        },
      ),
    ),
  );
}
