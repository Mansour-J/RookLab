import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/signals/signals.dart';

/// What the user hears and feels.
class SignalSettings extends ConsumerWidget {
  const SignalSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasSound = ref.watch(soundIsOnProvider);

    // Plays a move, to hear what was chosen.
    Future<void> select<T>(Future<void> Function(T choice) setting, T choice) {
      final saved = setting(choice);
      ref.read(signalsProvider).play(Sound.move);
      return saved;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.playSounds),
          subtitle: Text(l10n.explainSounds),
          value: hasSound,
          onChanged: (isOn) => unawaited(select(ref.read(soundIsOnProvider.notifier).select, isOn)),
        ),
        if (hasSound)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: ChoiceBar(
              choices: [
                (value: SoundSet.wood, label: l10n.soundsWood, icon: null),
                (value: SoundSet.sfx, label: l10n.soundsSfx, icon: null),
                (value: SoundSet.piano, label: l10n.soundsPiano, icon: null),
                (value: SoundSet.nes, label: l10n.soundsNes, icon: null),
                (value: SoundSet.futuristic, label: l10n.soundsFuturistic, icon: null),
              ],
              selected: ref.watch(soundSetProvider),
              onSelected: (set) =>
                  unawaited(select(ref.read(soundSetProvider.notifier).select, set)),
            ),
          ),
        if (Signals.canVibrate)
          SwitchTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.vibrate),
            subtitle: Text(l10n.explainVibration),
            value: ref.watch(vibrationIsOnProvider),
            onChanged: (isOn) => unawaited(ref.read(vibrationIsOnProvider.notifier).select(isOn)),
          ),
      ],
    );
  }
}
