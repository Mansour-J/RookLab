import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/exercises/puzzle_collections.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';
import 'package:rooklab/training/puzzles.dart';

/// Whether the next puzzle comes by itself after one that was solved.
final goesOnByItselfProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.nextPuzzleByItself,
    choices: const {'on': true, 'off': false},
    // What the puzzle was about is worth reading.
    fallback: false,
  ),
);

/// Asks which puzzles the user wants. Returns a record, because no theme is a choice too, or null if they have chosen
/// nothing. They can also have chosen another collection.
Future<(PuzzleTheme?,)?> showPuzzleChoice(BuildContext context, PuzzleTheme? selected) =>
    showDialog<(PuzzleTheme?,)>(context: context, builder: (_) => _PuzzleChoice(selected));

class _PuzzleChoice extends ConsumerWidget {
  const _PuzzleChoice(this.selected);

  final PuzzleTheme? selected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return SimpleDialog(
      title: Text(l10n.chooseTheme),
      // A phone has no room for wide margins.
      insetPadding: const EdgeInsets.all(16),
      children: [
        SwitchTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
          title: Text(l10n.goOnByItself),
          value: ref.watch(goesOnByItselfProvider),
          onChanged: (isOn) => unawaited(ref.read(goesOnByItselfProvider.notifier).select(isOn)),
        ),
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 24),
          title: Text(l10n.chooseCollection),
          trailing: const Icon(Icons.chevron_right),
          onTap: () =>
              unawaited(showDialog<void>(context: context, builder: (_) => const _Collections())),
        ),
        const Divider(),
        for (final theme in [null, ...PuzzleTheme.values])
          AsButton(
            child: SimpleDialogOption(
              onPressed: () => Navigator.pop(context, (theme,)),
              child: Semantics(
                selected: theme == selected,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(theme?.label(l10n) ?? l10n.allThemes)),
                      if (theme == selected) const Icon(Icons.check, size: 20),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Other puzzles than those that come with the app.
class _Collections extends StatelessWidget {
  const _Collections();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      scrollable: true,
      insetPadding: const EdgeInsets.all(16),
      contentPadding: const EdgeInsets.fromLTRB(24, 16, 16, 16),
      title: Text(l10n.chooseCollection),
      content: SizedBox(
        width: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l10n.aboutCollections),
            const SizedBox(height: 8),
            const PuzzleCollections(),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close))],
    );
  }
}
