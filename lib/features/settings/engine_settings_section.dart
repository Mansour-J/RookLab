import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/settings/engine_options.dart';
import 'package:rooklab/features/settings/picture_choice.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/report_kind.dart';
import 'package:rooklab/notation/limit_words.dart';
import 'package:rooklab/storage/setting.dart';

/// How the engine thinks, and what is shown of it.
class EngineSettingsSection extends ConsumerWidget {
  const EngineSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final savesPower = ref.watch(savesPowerProvider);
    final hasOwnThreads = ref.watch(engineThreadsProvider) != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _Choice(
                title: l10n.engineDepth,
                explanation: l10n.explainEngineDepth,
                provider: engineDepthProvider,
                labelOf: (depth) => depth == null ? l10n.unlimited : '$depth',
              ),
              const SizedBox(height: 16),
              _Choice(
                title: l10n.engineLines,
                explanation: l10n.explainEngineLines,
                provider: engineLinesProvider,
                labelOf: (lines) => '$lines',
              ),
              const SizedBox(height: 16),
              _Choice(
                title: l10n.reportKind,
                value: ref.watch(ref.watch(reportKindProvider).limitProvider).inWords(l10n),
                explanation: l10n.explainReportKind,
                provider: reportKindProvider,
                labelOf: (kind) => switch (kind) {
                  ReportKind.quick => l10n.quick,
                  ReportKind.deep => l10n.deep,
                },
              ),
              // With one thread there is nothing to choose, and an exact number counts for more.
              if (!savesPower && !hasOwnThreads) ...[
                const SizedBox(height: 16),
                _Choice(
                  title: l10n.enginePower,
                  provider: enginePowerProvider,
                  labelOf: (power) => switch (power) {
                    EnginePower.low => l10n.powerLow,
                    EnginePower.half => l10n.powerHalf,
                    EnginePower.full => l10n.powerFull,
                  },
                ),
              ],
            ],
          ),
        ),
        SwitchTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.savePower),
          subtitle: Text(l10n.explainSavePower),
          value: savesPower,
          onChanged: (isSaving) =>
              unawaited(ref.read(savesPowerProvider.notifier).select(isSaving)),
        ),
        SwitchTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.bestMoveArrow),
          value: ref.watch(bestMoveArrowProvider),
          onChanged: (isShown) =>
              unawaited(ref.read(bestMoveArrowProvider.notifier).select(isShown)),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.advanced),
          subtitle: Text(
            ref.watch(engineDeviceProvider).isUnrestricted
                ? l10n.explainAdvancedOnDesktop
                : l10n.explainAdvanced,
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.go(EngineOptions.path),
        ),
      ],
    );
  }
}

class _Choice<T> extends ConsumerWidget {
  const _Choice({
    required this.title,
    this.value,
    this.explanation,
    required this.provider,
    required this.labelOf,
  });

  final String title;

  /// More about what is selected.
  final String? value;

  final String? explanation;
  final SettingProvider<T> provider;
  final String Function(T choice) labelOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selected = ref.watch(provider);
    final setting = ref.read(provider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingTitle(title, value: value, explanation: explanation),
        ChoiceBar<T>(
          choices: [
            for (final choice in setting.choices.values)
              (value: choice, label: labelOf(choice), icon: null),
          ],
          selected: selected,
          onSelected: (choice) => unawaited(setting.select(choice)),
        ),
      ],
    );
  }
}
