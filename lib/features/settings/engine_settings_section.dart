import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/setting.dart';

/// How the engine thinks, and what is shown of it.
class EngineSettingsSection extends ConsumerWidget {
  const EngineSettingsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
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
                title: l10n.gameDepth,
                explanation: l10n.explainGameDepth,
                provider: gameDepthProvider,
                labelOf: (depth) => '$depth',
              ),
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
          ),
        ),
        SwitchTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.bestMoveArrow),
          value: ref.watch(bestMoveArrowProvider),
          onChanged: (isShown) =>
              unawaited(ref.read(bestMoveArrowProvider.notifier).select(isShown)),
        ),
      ],
    );
  }
}

class _Choice<T> extends ConsumerWidget {
  const _Choice({
    required this.title,
    this.explanation,
    required this.provider,
    required this.labelOf,
  });

  final String title;
  final String? explanation;
  final SettingProvider<T> provider;
  final String Function(T choice) labelOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final selected = ref.watch(provider);
    final setting = ref.read(provider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: theme.textTheme.titleMedium),
        if (explanation case final explanation?)
          Text(
            explanation,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        const SizedBox(height: 8),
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
