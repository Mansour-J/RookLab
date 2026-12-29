import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/games/player_icon.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/online/players.dart';

/// The players that the user has added who could be the same person as another one. The accounts of the user are
/// together anyway.
final possibleAccountsProvider = Provider.autoDispose.family<List<GamesOfPlayer>, GamesOfPlayer>((
  ref,
  player,
) {
  final players = ref.watch(playersProvider);
  return [
    for (final other in ref.watch(knownPlayersProvider))
      if (other != player && !players.find(other.site, other.name)!.isUser) other,
  ];
});

/// Asks which other account is that of [player], and puts them together. Returns the person, or null if the user
/// changes their mind.
Future<GamesOfPerson?> showJoinDialog(BuildContext context, GamesOfPlayer player) =>
    showDialog<GamesOfPerson>(context: context, builder: (context) => _JoinDialog(player));

class _JoinDialog extends ConsumerWidget {
  const _JoinDialog(this.player);

  final GamesOfPlayer player;

  void _join(BuildContext context, WidgetRef ref, GamesOfPlayer other) {
    // The other one may have several already.
    final accounts = ref.read(accountsProvider(ref.read(wholePersonProvider(other))));
    final person = ref.read(peopleProvider.notifier).join([player, ...accounts]);
    Navigator.pop(context, person);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.joinAccounts),
      contentPadding: const EdgeInsets.symmetric(vertical: 16),
      content: SizedBox(
        width: 400,
        child: ListView(
          shrinkWrap: true,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(l10n.explainJoinAccounts(player.name)),
            ),
            for (final other in ref.watch(possibleAccountsProvider(player)))
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                leading: PlayerIcon(site: other.site, name: other.name, size: 36),
                title: Text(other.name),
                subtitle: Text(other.site.title),
                onTap: () => _join(context, ref, other),
              ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel))],
    );
  }
}
