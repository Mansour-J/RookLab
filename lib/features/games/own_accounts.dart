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

/// Whether one of the sites has never said which games the user has played there, because it could not be asked.
final isUnansweredProvider = Provider.autoDispose<bool>(
  (ref) => ref
      .watch(accountsProvider(const UserGames()))
      .any(
        (it) =>
            ref.watch(playerGamesProvider(it).exists) &&
            ref.watch(
              playerGamesProvider(it).select((games) => games.problem != null && !games.hasLoaded),
            ),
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

    OnlineProblem? problemOf(GamesOfPlayer account) =>
        ref.watch(playerGamesProvider(account).exists)
        ? ref.watch(playerGamesProvider(account).select((it) => it.problem))
        : null;

    InlineSpan spanOf(GamesOfPlayer account) {
      final problem = problemOf(account);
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

    final accounts = ref.watch(accountsProvider(const UserGames()));
    return Row(
      mainAxisSize: isInTitle ? MainAxisSize.min : MainAxisSize.max,
      children: [
        const Icon(Icons.person),
        const SizedBox(width: 8),
        Flexible(
          fit: isInTitle ? FlexFit.loose : FlexFit.tight,
          child: isInTitle
              ? _InTitle(switch (accounts.where((it) => problemOf(it) != null)) {
                  final troubled when troubled.isNotEmpty => troubled.map(spanOf),
                  _ when accounts.length <= 2 => accounts.map(spanOf),
                  _ => [
                    TextSpan(
                      text: accounts.map((it) => it.name).join(', '),
                      style: theme.textTheme.titleSmall,
                    ),
                  ],
                }, style: faint)
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final account in accounts) Text.rich(spanOf(account), style: faint),
                  ],
                ),
        ),
      ],
    );
  }
}

/// The title has room for two lines: two names, or what is wrong with one. The rest shows when the mouse is there, and
/// a screen reader says all of it.
class _InTitle extends StatelessWidget {
  const _InTitle(this.lines, {required this.style});

  final Iterable<InlineSpan> lines;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final text = TextSpan(
      children: [
        for (final (index, line) in lines.indexed) ...[
          if (index > 0) const TextSpan(text: '\n'),
          line,
        ],
      ],
    );
    final lineHeight = (style?.fontSize ?? 14) * (style?.height ?? 1.4);
    return Tooltip(
      message: text.toPlainText(),
      excludeFromSemantics: true,
      child: Text.rich(
        text,
        style: style,
        maxLines: MediaQuery.textScalerOf(context).scale(2 * lineHeight) > kToolbarHeight ? 1 : 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
