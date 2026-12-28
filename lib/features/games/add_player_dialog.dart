import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/online/online_game.dart';

/// Asks for a player on Lichess or Chess.com, or for a better name if [wrong] is none. Returns null if the
/// user has changed their mind.
Future<GamesOfPlayer?> showAddPlayerDialog(BuildContext context, {GamesOfPlayer? wrong}) =>
    showDialog(context: context, builder: (_) => _AddPlayerDialog(wrong));

class _AddPlayerDialog extends StatefulWidget {
  const _AddPlayerDialog(this.wrong);

  final GamesOfPlayer? wrong;

  @override
  State<_AddPlayerDialog> createState() => _AddPlayerDialogState();
}

class _AddPlayerDialogState extends State<_AddPlayerDialog> {
  late final _name = TextEditingController(text: widget.wrong?.name);
  late GameSite _site = widget.wrong?.site ?? GameSite.lichess;
  bool _isWrong = false;

  /// What a name can be on either site.
  static final _possible = RegExp(r'^[\w-]{2,30}$');

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _finish() {
    final name = _name.text.trim();
    if (_possible.hasMatch(name)) {
      Navigator.pop(context, GamesOfPlayer(_site, name));
    } else {
      setState(() => _isWrong = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.addPlayer),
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
            const SizedBox(height: 12),
            Text(
              l10n.explainOnline,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(onPressed: _finish, child: Text(l10n.showPlayer)),
      ],
    );
  }
}
