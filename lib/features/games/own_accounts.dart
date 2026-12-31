import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/games/games_tab.dart';
import 'package:rooklab/features/games/player_entries.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/notation/game_speed_words.dart';
import 'package:rooklab/online/online_game.dart';

/// Whether one of the sites is being asked for games of the user.
final isLookingProvider = Provider.autoDispose<bool>(
  (ref) => ref
      .watch(accountsProvider(const UserGames()))
      .any(
        (it) =>
            ref.watch(playerGamesProvider(it).exists) &&
            ref.watch(playerGamesProvider(it).select((games) => games.isLoading)),
      ),
);

/// What the user is called on the sites, and how strong they are there. If a site cannot be asked for new games, this
/// says so in the same place, so that nothing else moves.
class OwnAccounts extends ConsumerWidget {
  const OwnAccounts({super.key, this.isInTitle = false});

  /// Where there is less room for it. The page has the ratings too.
  final bool isInTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final ratings = ref.watch(currentRatingsProvider(const UserGames()));

    InlineSpan spanOf(GamesOfPlayer account) {
      final problem = ref.watch(playerGamesProvider(account).exists)
          ? ref.watch(playerGamesProvider(account).select((it) => it.problem))
          : null;
      final rating = ratings.where((it) => it.account == account).firstOrNull;
      return TextSpan(
        children: [
          TextSpan(text: account.name, style: theme.textTheme.titleSmall),
          TextSpan(
            text: switch (problem) {
              null =>
                ' ${[account.site.title, if (!isInTitle && rating != null) '${rating.speed.label(l10n)}\u00a0${rating.rating}'].join(' · ')}',
              OnlineProblem.notConnected ||
              OnlineProblem.siteFailed => ' ${l10n.siteNoAnswer(account.site.title)}',
              _ => ' ${problem.explain(l10n, account)}',
            },
          ),
        ],
      );
    }

    return Row(
      mainAxisSize: isInTitle ? MainAxisSize.min : MainAxisSize.max,
      children: [
        const Icon(Icons.person),
        const SizedBox(width: 8),
        Flexible(
          fit: isInTitle ? FlexFit.loose : FlexFit.tight,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final account in ref.watch(accountsProvider(const UserGames())))
                Text.rich(
                  spanOf(account),
                  style: faint,
                  maxLines: isInTitle ? 1 : null,
                  overflow: isInTitle ? TextOverflow.ellipsis : null,
                ),
            ],
          ),
        ),
      ],
    );
  }
}
