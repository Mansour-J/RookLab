import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// A choice between the usual clocks.
class ClockPicker extends ConsumerWidget {
  const ClockPicker({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final setting = ref.read(timeControlProvider.notifier);
    final selected = ref.watch(timeControlProvider);
    return Wrap(
      spacing: 8,
      children: [
        for (final control in setting.choices.values)
          ChoiceChip(
            showCheckmark: false,
            label: Text(
              control?.name ?? l10n.noClock,
              semanticsLabel: control == null
                  ? null
                  : l10n.spokenTimeControl(control.minutes, control.increment),
            ),
            selected: control == selected,
            onSelected: (_) {
              unawaited(setting.select(control));
              SelectionFeedback.give(context);
            },
          ),
      ],
    );
  }
}
