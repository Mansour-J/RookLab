import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/games/players_screen.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';

/// The players that the user has looked at, to get back to them with one tap: first the user, then the
/// others from the last one on. Takes no room if there are none.
class PlayerStrip extends ConsumerWidget {
  const PlayerStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sites = GameSite.values.asNameMap();
    final players = [
      for (final player in ref.watch(playersProvider))
        if (sites[player.site] case final site?) (site: site, row: player),
    ];
    if (players.isEmpty) return const SizedBox();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: Row(
        spacing: 8,
        children: [
          for (final (:site, :row) in players)
            ActionChip(
              avatar: SiteIcon(site, size: 24),
              label: Text(
                row.isUser ? '${row.name} · ${l10n.you}' : row.name,
                semanticsLabel: [row.name, site.title, if (row.isUser) l10n.you].join(', '),
              ),
              tooltip: site.title,
              onPressed: () => context.go(playerLocation(site, row.name)),
            ),
        ],
      ),
    );
  }
}
