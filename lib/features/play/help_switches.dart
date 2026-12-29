import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// How the engine helps the user during a game.
class HelpSwitches extends ConsumerWidget {
  const HelpSwitches({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return SwitchTile(
      title: Text(l10n.playFeedback),
      subtitle: Text(l10n.explainPlayFeedback),
      value: ref.watch(playFeedbackProvider),
      onChanged: (isOn) => unawaited(ref.read(playFeedbackProvider.notifier).select(isOn)),
    );
  }
}
