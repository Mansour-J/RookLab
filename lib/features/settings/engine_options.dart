import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/features/settings/own_engine_setting.dart';
import 'package:rooklab/features/settings/picture_choice.dart';
import 'package:rooklab/features/settings/step_slider.dart';
import 'package:rooklab/features/settings/tablebase_setting.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/report_kind.dart';
import 'package:rooklab/notation/limit_words.dart';

/// What most people never need to know about the engine.
class EngineOptions extends ConsumerWidget {
  const EngineOptions({super.key});

  static const path = '/settings/engine';

  static const _maxContentWidth = 560.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final EngineDevice(:isPhone, :isUnrestricted) = ref.watch(engineDeviceProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.advanced)),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => ListView(
            padding: EdgeInsets.symmetric(
              horizontal: math.max(16, (constraints.maxWidth - _maxContentWidth) / 2),
              vertical: 8,
            ),
            children: [
              _Section(
                title: l10n.reportKind,
                explanation: l10n.explainReportLimits,
                children: [for (final kind in ReportKind.values) _ReportLimit(kind)],
              ),
              _Section(
                title: l10n.positionOnBoard,
                children: [const _NodeLimit(), if (!isPhone) const _HiddenWindow()],
              ),
              _Section(title: l10n.processorAndMemory, children: const [_Threads(), _Memory()]),
              if (isUnrestricted) ...[
                _Section(
                  title: l10n.tablebases,
                  explanation: l10n.explainTablebases,
                  children: const [TablebaseSetting()],
                ),
                _Section(
                  title: l10n.ownEngine,
                  explanation: l10n.explainOwnEngine,
                  children: const [OwnEngineSetting()],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.explanation, required this.children});

  final String title;
  final String? explanation;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Semantics(
            container: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
                  ),
                ),
                if (explanation case final explanation?) ...[
                  const SizedBox(height: 4),
                  Text(
                    explanation,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

/// When the engine is done with a position of a game.
class _ReportLimit extends ConsumerStatefulWidget {
  const _ReportLimit(this.kind);

  final ReportKind kind;

  @override
  ConsumerState<_ReportLimit> createState() => _ReportLimitState();
}

class _ReportLimitState extends ConsumerState<_ReportLimit> {
  /// What was chosen before, for somebody who only wants to see what else there is.
  final _earlier = <LimitKind, EngineLimit>{};

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final provider = widget.kind.limitProvider;
    final limit = ref.watch(provider);
    final selected = LimitKind.of(limit);
    void select(EngineLimit limit) => unawaited(ref.read(provider.notifier).select(limit));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingTitle(switch (widget.kind) {
          ReportKind.quick => l10n.quickReport,
          ReportKind.deep => l10n.deepReport,
        }),
        ChoiceBar<LimitKind>(
          choices: [
            (value: LimitKind.depth, label: l10n.engineDepth, icon: null),
            (value: LimitKind.time, label: l10n.limitByTime, icon: null),
            (value: LimitKind.nodes, label: l10n.limitByNodes, icon: null),
          ],
          selected: selected,
          onSelected: (next) {
            _earlier[selected] = limit;
            select(_earlier[next] ?? next.usualFor(widget.kind));
          },
        ),
        const SizedBox(height: 12),
        StepSlider(
          key: ValueKey(selected),
          steps: selected.choices,
          selected: limit,
          labelOf: (limit) => limit.inWords(l10n),
          // The slider says the same to a screen reader.
          titleOf: (limit) => ExcludeSemantics(child: Text(limit.inWords(l10n))),
          onSelected: select,
        ),
      ],
    );
  }
}

class _NodeLimit extends ConsumerWidget {
  const _NodeLimit();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final setting = ref.read(engineNodesProvider.notifier);
    String labelOf(int? nodes) => nodes == null ? l10n.noLimit : l10n.nodeCount(nodes);
    return StepSlider(
      steps: setting.choices.values.toList(),
      selected: ref.watch(engineNodesProvider),
      labelOf: labelOf,
      titleOf: (nodes) =>
          SettingTitle(l10n.nodeLimit, value: labelOf(nodes), explanation: l10n.explainNodeLimit),
      onSelected: (nodes) => unawaited(setting.select(nodes)),
    );
  }
}

class _HiddenWindow extends ConsumerWidget {
  const _HiddenWindow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return SwitchTile(
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.thinkWhileHidden),
      subtitle: Text(l10n.explainThinkWhileHidden),
      value: ref.watch(thinksWhileHiddenProvider),
      onChanged: (goesOn) => unawaited(ref.read(thinksWhileHiddenProvider.notifier).select(goesOn)),
    );
  }
}

class _Threads extends ConsumerWidget {
  const _Threads();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final EngineDevice(:processors) = ref.watch(engineDeviceProvider);
    final isSaving = ref.watch(savesPowerProvider);
    final usual = isSaving ? 1 : ref.watch(enginePowerProvider).threads(processors);
    String labelOf(int? threads) => threads == null ? l10n.automaticValue('$usual') : '$threads';
    return StepSlider<int?>(
      steps: [null, for (var threads = 1; threads <= processors; threads++) threads],
      selected: isSaving ? null : ref.watch(engineThreadsProvider),
      labelOf: labelOf,
      titleOf: (threads) => SettingTitle(
        l10n.threads,
        value: labelOf(threads),
        explanation: isSaving ? l10n.threadsWhileSaving : l10n.explainThreads(processors),
      ),
      onSelected: isSaving
          ? null
          : (threads) => unawaited(ref.read(engineThreadsProvider.notifier).select(threads)),
    );
  }
}

class _Memory extends ConsumerWidget {
  const _Memory();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final usual = l10n.megabytes(ref.watch(engineSizeProvider).ordinaryMemory);
    final hasFailed = ref.watch(engineTroublesProvider).contains(EngineTrouble.memory);
    String labelOf(int? memory) =>
        memory == null ? l10n.automaticValue(usual) : l10n.megabytes(memory);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StepSlider<int?>(
          steps: [null, ...ref.watch(engineDeviceProvider).memorySizes],
          selected: ref.watch(engineMemoryProvider),
          labelOf: labelOf,
          titleOf: (memory) => SettingTitle(
            l10n.engineMemory,
            value: labelOf(memory),
            explanation: l10n.explainEngineMemory,
          ),
          onSelected: (memory) => unawaited(ref.read(engineMemoryProvider.notifier).select(memory)),
        ),
        if (hasFailed) Notice.error(l10n.memoryFailed(usual)),
      ],
    );
  }
}
