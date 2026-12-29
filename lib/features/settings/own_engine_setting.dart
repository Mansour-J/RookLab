import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/features/settings/tablebase_setting.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/places.dart';

/// The engine of the user, and whether it works.
class OwnEngineSetting extends ConsumerWidget {
  const OwnEngineSetting({super.key});

  Future<void> _choose(WidgetRef ref) async {
    final program = await ref.read(chooseProgramProvider)();
    if (program == null || !ref.context.mounted) return;
    await ref.read(programCheckProvider.notifier).check(program);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final engine = ref.watch(ownEngineProvider);
    final (:isChecking, :problem) = ref.watch(programCheckProvider);
    final checker = ref.read(programCheckProvider.notifier);
    final hasFailed = ref.watch(engineTroublesProvider).contains(EngineTrouble.ownEngine);
    final isFromHere = engine?.computer == ref.watch(engineDeviceProvider).name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (engine != null) ...[
          ChosenPlace(icon: Icons.memory, title: engine.name, path: engine.path),
          if (!isFromHere)
            Notice.warning(l10n.engineFromElsewhere)
          else if (hasFailed)
            Notice.error(l10n.ownEngineFailed(engine.name)),
        ],
        if (problem != null)
          Notice.error(switch (problem) {
            ProgramProblem.doesNotStart => l10n.programDoesNotStart,
            ProgramProblem.noEngine => l10n.programIsNoEngine,
            ProgramProblem.useless => l10n.programIsUseless,
          }),
        if (engine != null || problem != null) const SizedBox(height: 8),
        if (isChecking)
          Row(
            children: [
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text(l10n.checkingEngine)),
              TextButton(onPressed: checker.cancel, child: Text(l10n.cancel)),
            ],
          )
        else
          Wrap(
            spacing: 8,
            children: [
              if (engine == null)
                OutlinedButton.icon(
                  onPressed: () => unawaited(_choose(ref)),
                  icon: const Icon(Icons.memory),
                  label: Text(l10n.chooseEngine),
                )
              else ...[
                OutlinedButton(
                  onPressed: () => unawaited(_choose(ref)),
                  child: Text(l10n.chooseOtherEngine),
                ),
                if (hasFailed && isFromHere)
                  TextButton(
                    onPressed: () => unawaited(checker.check(engine.path)),
                    child: Text(l10n.tryAgain),
                  ),
                TextButton(
                  onPressed: () {
                    checker.cancel();
                    unawaited(ref.read(ownEngineProvider.notifier).select(null));
                  },
                  child: Text(l10n.remove),
                ),
              ],
            ],
          ),
      ],
    );
  }
}
