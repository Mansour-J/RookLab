import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/online/online_game.dart';

/// Whether somebody can have this [name] on either site.
bool isPlayerName(String name) => _possibleName.hasMatch(name);

final _possibleName = RegExp(r'^[\w-]{2,30}$');

/// Asks for a player on Lichess or Chess.com, or for a better name if [wrong] is none, and whether that is the
/// user. [isUser] is what is chosen at first, and stays so if it is not to be asked. Returns null if the user has changed their mind.
Future<({GamesOfPlayer player, bool isUser})?> showAddPlayerDialog(
  BuildContext context, {
  GamesOfPlayer? wrong,
  required bool isUser,
  bool asksWhose = true,
}) => showDialog(
  context: context,
  builder: (_) => _AddPlayerDialog(wrong, isUser: isUser, asksWhose: asksWhose),
);

class _AddPlayerDialog extends StatefulWidget {
  const _AddPlayerDialog(this.wrong, {required this.isUser, required this.asksWhose});

  final GamesOfPlayer? wrong;
  final bool isUser;
  final bool asksWhose;

  @override
  State<_AddPlayerDialog> createState() => _AddPlayerDialogState();
}

class _AddPlayerDialogState extends State<_AddPlayerDialog> {
  late final _name = TextEditingController(text: widget.wrong?.name);
  late GameSite _site = widget.wrong?.site ?? GameSite.lichess;
  late bool _isUser = widget.isUser;
  bool _isWrong = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _finish() {
    final name = _name.text.trim();
    if (isPlayerName(name)) {
      Navigator.pop(context, (player: GamesOfPlayer(_site, name), isUser: _isUser));
    } else {
      setState(() => _isWrong = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(widget.asksWhose ? l10n.addPlayer : l10n.addYourself),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // A ChoiceBar has to know its width, which a dialog finds out from what is in it.
            SegmentedButton<GameSite>(
              showSelectedIcon: false,
              segments: [
                for (final site in GameSite.values)
                  ButtonSegment(value: site, label: Text(site.title)),
              ],
              selected: {_site},
              onSelectionChanged: (selection) {
                setState(() => _site = selection.single);
                SelectionFeedback.give(context);
              },
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.done,
              onChanged: (_) {
                if (_isWrong) setState(() => _isWrong = false);
              },
              onSubmitted: (_) => _finish(),
              decoration: InputDecoration(
                labelText: l10n.playerName,
                prefixIcon: const Icon(Icons.person_search_outlined),
                errorText: _isWrong ? l10n.notAName : null,
              ),
            ),
            const SizedBox(height: 16),
            if (widget.asksWhose) ...[
              Text(l10n.whoseGames, style: theme.textTheme.titleSmall),
              RadioGroup<bool>(
                groupValue: _isUser,
                onChanged: (isUser) {
                  setState(() => _isUser = isUser!);
                  SelectionFeedback.give(context);
                },
                child: Column(
                  children: [
                    for (final (isUser, label) in [
                      (true, l10n.gamesAreMine),
                      (false, l10n.gamesOfOthers),
                    ])
                      RadioListTile(
                        value: isUser,
                        title: Text(label),
                        contentPadding: EdgeInsets.zero,
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
            Text(
              l10n.explainOnline,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(onPressed: _finish, child: Text(l10n.add)),
      ],
    );
  }
}
