import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/features/games/add_player_dialog.dart';
import 'package:rooklab/features/games/claim_player.dart';
import 'package:rooklab/features/games/games_tab.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/features/games/who_are_you.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/online/online_game.dart';

/// Finds out what the user is called on Lichess or Chess.com. On the page about their own games there is no question
/// whose games these are. Once a site has said that there is such a player, that is the user, and this has done its work.
class OwnName extends ConsumerStatefulWidget {
  const OwnName({super.key});

  @override
  ConsumerState<OwnName> createState() => _OwnNameState();
}

class _OwnNameState extends ConsumerState<OwnName> {
  final _name = TextEditingController();
  final _focus = FocusNode();
  GameSite _site = GameSite.lichess;
  bool _isWrong = false;

  /// Whom the site was asked for. Null again as soon as the user writes something else.
  GamesOfPlayer? _asked;

  @override
  void initState() {
    super.initState();
    // Whoever left the page before the site had answered finds here what they wrote, and can still correct it.
    if (ref.read(pendingClaimsProvider).lastOrNull case final asked?) {
      _asked = asked;
      _site = asked.site;
      _name.text = asked.name;
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Whoever corrects a name is not the player that they wrote first.
  void _forget() {
    if (_asked case final asked?) ref.read(pendingClaimsProvider.notifier).take(asked);
    _asked = null;
  }

  void _onChanged() {
    if (_isWrong || _asked != null) {
      setState(() {
        _forget();
        _isWrong = false;
      });
    }
  }

  void _find() {
    final name = _name.text.trim();
    if (!isPlayerName(name)) {
      setState(() => _isWrong = true);
      _focus.requestFocus();
      return;
    }
    _focus.unfocus();
    final player = GamesOfPlayer(_site, name);
    setState(() {
      _forget();
      _asked = player;
    });
    ref.read(addPlayerProvider)(player, isUser: true);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.colorScheme.onSurfaceVariant;
    final asked = _asked;
    // Watching them asks the site for them.
    final games = asked == null ? null : ref.watch(playerGamesProvider(asked));
    final isLoading = games?.isLoading ?? false;
    final hasNames = ref.watch(hasNamesProvider);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (hasNames) ...[const WhichIsYou(), const SizedBox(height: 16)],
            Semantics(
              header: true,
              child: Text(
                hasNames ? l10n.noneOfThese : l10n.whoAreYou,
                style: theme.textTheme.titleMedium?.copyWith(fontSize: 18),
              ),
            ),
            const SizedBox(height: 2),
            Text(l10n.oneNameIsEnough, style: theme.textTheme.bodyMedium?.copyWith(color: faint)),
            const SizedBox(height: 12),
            ChoiceBar<GameSite>(
              choices: [
                for (final site in GameSite.values) (value: site, label: site.title, icon: null),
              ],
              selected: _site,
              onSelected: (site) => setState(() {
                _forget();
                _site = site;
              }),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              focusNode: _focus,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onChanged: (_) => _onChanged(),
              onSubmitted: (_) => _find(),
              decoration: InputDecoration(
                labelText: l10n.yourNameThere,
                floatingLabelBehavior: FloatingLabelBehavior.never,
                prefixIcon: const Icon(Icons.person),
                errorMaxLines: 4,
                errorText: _isWrong ? l10n.notAName : games?.problem?.explain(l10n, asked!),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: isLoading ? null : _find,
              child: Text(isLoading ? l10n.loadingGames(_site.title) : l10n.findMyGames),
            ),
            const SizedBox(height: 8),
            Text(
              l10n.explainOwnName(_site.title),
              style: theme.textTheme.bodySmall?.copyWith(color: faint),
            ),
          ],
        ),
      ),
    );
  }
}
