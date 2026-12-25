import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';

/// The page with the games of a player.
String playerLocation(GameSite site, String name) =>
    '/games/players/${site.name}/${Uri.encodeComponent(name)}';

/// Finds players on Lichess and Chess.com, and has those that were looked at before.
class PlayersScreen extends ConsumerStatefulWidget {
  const PlayersScreen({super.key});

  @override
  ConsumerState<PlayersScreen> createState() => _PlayersScreenState();
}

class _PlayersScreenState extends ConsumerState<PlayersScreen> {
  final _name = TextEditingController();
  GameSite _site = GameSite.lichess;
  bool _isWrong = false;

  /// What a name can be on either site.
  static final _possible = RegExp(r'^[\w-]{2,30}$');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _open() {
    final name = _name.text.trim();
    if (_possible.hasMatch(name)) {
      context.go(playerLocation(_site, name));
    } else {
      setState(() => _isWrong = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final players = ref.watch(playersProvider);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.go('/games'),
          tooltip: l10n.backToGames,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(l10n.findPlayer),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              ChoiceBar<GameSite>(
                choices: [
                  for (final site in GameSite.values) (value: site, label: site.title, icon: null),
                ],
                selected: _site,
                onSelected: (site) => setState(() => _site = site),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                autocorrect: false,
                enableSuggestions: false,
                textInputAction: TextInputAction.search,
                onChanged: (_) {
                  if (_isWrong) setState(() => _isWrong = false);
                },
                onSubmitted: (_) => _open(),
                decoration: InputDecoration(
                  labelText: l10n.playerName,
                  prefixIcon: const Icon(Icons.person_search_outlined),
                  errorText: _isWrong ? l10n.notAName : null,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton(onPressed: _open, child: Text(l10n.showGames)),
              const SizedBox(height: 12),
              Text(l10n.explainOnline, style: faint),
              if (players.isNotEmpty) ...[
                const SizedBox(height: 28),
                Text(l10n.knownPlayers, style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                for (final player in players)
                  if (GameSite.values.asNameMap()[player.site] case final site?)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: SiteIcon(site),
                      title: Text(player.name),
                      subtitle: Text([site.title, if (player.isUser) l10n.you].join(' · ')),
                      onTap: () => context.go(playerLocation(site, player.name)),
                      trailing: IconButton(
                        onPressed: () => ref.read(playersProvider.notifier).delete(player),
                        tooltip: l10n.forgetPlayer(player.name),
                        icon: const Icon(Icons.close),
                      ),
                    ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Tells the sites apart by colour. Their logos are theirs.
class SiteIcon extends StatelessWidget {
  const SiteIcon(this.site, {super.key, this.size = 44});

  final GameSite site;
  final double size;

  @override
  Widget build(BuildContext context) => AccentIcon(
    Icons.person,
    size: size,
    accent: switch (site) {
      GameSite.lichess => Accent.blue,
      GameSite.chessCom => Accent.green,
    },
  );
}
