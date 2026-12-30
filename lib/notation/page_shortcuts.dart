import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/hold_button.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// The keys that do the same on every page.
abstract final class Keys {
  static const back = SingleActivator(LogicalKeyboardKey.arrowLeft);
  static const forward = SingleActivator(LogicalKeyboardKey.arrowRight);
  static const up = SingleActivator(LogicalKeyboardKey.arrowUp);
  static const down = SingleActivator(LogicalKeyboardKey.arrowDown);
  static const toStart = SingleActivator(LogicalKeyboardKey.home);
  static const toEnd = SingleActivator(LogicalKeyboardKey.end);
  static const previousGame = SingleActivator(LogicalKeyboardKey.pageUp);
  static const nextGame = SingleActivator(LogicalKeyboardKey.pageDown);

  /// As on the Board screen, but without Ctrl, because nothing is typed there.
  static const flip = SingleActivator(LogicalKeyboardKey.keyF, includeRepeats: false);

  /// For the main button of an exercise.
  static const goOn = SingleActivator(LogicalKeyboardKey.enter, includeRepeats: false);

  static const help = SingleActivator(LogicalKeyboardKey.f1, includeRepeats: false);
}

/// The ways through the moves of a game. Each is null if there is nowhere to go.
typedef MoveSteps = ({
  VoidCallback? toStart,
  VoidCallback? back,
  VoidCallback? forward,
  VoidCallback? toEnd,
});

extension MoveStepsInWords on MoveSteps {
  List<PageKey> keys(AppLocalizations l10n) => [
    PageKey(const [Keys.back], l10n.previousMove, back),
    PageKey(const [Keys.forward], l10n.nextMove, forward),
    PageKey(const [Keys.toStart], l10n.firstPosition, toStart),
    PageKey(const [Keys.toEnd], l10n.lastPosition, toEnd),
  ];

  /// The four buttons, from the start to the end.
  List<Widget> buttons(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return [
      for (final (icon, label, key, action, isStep) in [
        (Icons.first_page, l10n.firstPosition, Keys.toStart, toStart, false),
        (Icons.chevron_left, l10n.previousMove, Keys.back, back, true),
        (Icons.chevron_right, l10n.nextMove, Keys.forward, forward, true),
        (Icons.last_page, l10n.lastPosition, Keys.toEnd, toEnd, false),
      ])
        if (isStep)
          HoldButton(icon: icon, label: withKey(context, label, key), onPressed: action)
        else
          IconButton(onPressed: action, tooltip: withKey(context, label, key), icon: Icon(icon)),
    ];
  }

  /// One step back or on, for the wheel of a mouse and for swiping.
  void step(int offset) => (offset < 0 ? back : forward)?.call();
}

/// Lets the [keys] of a page work, and F1 and `?` list them.
class PageShortcuts extends StatelessWidget {
  const PageShortcuts({super.key, required this.keys, required this.child});

  final List<PageKey> keys;
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      PageKeys(keys: keys, onShowKeys: () => unawaited(showPageKeys(context, keys)), child: child);
}

/// Lists the [keys] of a page.
Future<void> showPageKeys(BuildContext context, List<PageKey> keys) {
  final platform = Theme.of(context).platform;
  return showShortcuts(context, [
    for (final key in keys) (label: key.label, keys: keyName(key.keys.first, platform)),
  ]);
}

/// Lists the keys that work on a page. Some of them do things that have no button.
Future<void> showShortcuts(BuildContext context, List<({String label, String keys})> shortcuts) =>
    showDialog(context: context, builder: (context) => _ShortcutsDialog(shortcuts));

class _ShortcutsDialog extends StatelessWidget {
  const _ShortcutsDialog(this.shortcuts);

  final List<({String label, String keys})> shortcuts;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AlertDialog(
      title: Text(l10n.keyboardShortcuts),
      scrollable: true,
      content: SizedBox(
        width: 360,
        child: Column(
          children: [
            for (final (:label, :keys) in [
              ...shortcuts,
              // These work everywhere.
              (label: l10n.nextButton, keys: 'Tab'),
              (label: l10n.keyboardShortcuts, keys: keyName(Keys.help, theme.platform)),
            ])
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: MergeSemantics(
                  child: Row(
                    children: [
                      Expanded(child: Text(label)),
                      const SizedBox(width: 16),
                      Text(
                        keys,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close))],
    );
  }
}
