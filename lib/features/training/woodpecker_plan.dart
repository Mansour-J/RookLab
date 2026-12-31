import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/setting_title.dart';
import 'package:rooklab/design/step_slider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/woodpecker.dart';

const _cycles = [3, 4, 5, 6, 7, 8, 9, 10, 12, 15];
const _goals = [null, 90, 80, 70, 60, 50];
const _breaks = [0, 1, 2, 3, 4, 5, 7, 10, 14];

/// How a set is trained.
class PlanFields extends StatelessWidget {
  const PlanFields(this.plan, {super.key, required this.onChanged});

  final WoodpeckerPlan plan;
  final ValueChanged<WoodpeckerPlan> onChanged;

  void _change({int? cycles, (int?,)? goal, int? breakDays, CycleOrder? order}) => onChanged((
    cycles: cycles ?? plan.cycles,
    goal: goal == null ? plan.goal : goal.$1,
    breakDays: breakDays ?? plan.breakDays,
    order: order ?? plan.order,
  ));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String goalInWords(int? goal) => l10n.planGoal('${goal ?? 100}');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        StepSlider(
          steps: _cycles,
          selected: plan.cycles,
          labelOf: l10n.planCycles,
          titleOf: (cycles) => SettingTitle(l10n.planCycles(cycles), explanation: l10n.aboutCycles),
          onSelected: (cycles) => _change(cycles: cycles),
        ),
        StepSlider(
          steps: _goals,
          selected: plan.goal,
          labelOf: goalInWords,
          titleOf: (goal) => SettingTitle(goalInWords(goal)),
          onSelected: (goal) => _change(goal: (goal,)),
        ),
        StepSlider(
          steps: _breaks,
          selected: plan.breakDays,
          labelOf: l10n.planBreak,
          titleOf: (days) => SettingTitle(l10n.planBreak(days)),
          onSelected: (days) => _change(breakDays: days),
        ),
        SettingTitle(l10n.orderTitle, explanation: l10n.aboutOrder(plan.order.name)),
        ChoiceBar(
          choices: [
            (value: CycleOrder.same, label: l10n.orderSame, icon: null),
            (value: CycleOrder.shuffled, label: l10n.orderShuffled, icon: null),
            (value: CycleOrder.hardestFirst, label: l10n.orderHardestFirst, icon: null),
          ],
          selected: plan.order,
          onSelected: (order) => _change(order: order),
        ),
      ],
    );
  }
}

/// Lets the user change the name and the plan of [set], and what holds for all sets.
Future<void> showSetOptions(BuildContext context, WoodpeckerSet set) =>
    showDialog<void>(context: context, builder: (_) => _SetOptions(set));

class _SetOptions extends ConsumerStatefulWidget {
  const _SetOptions(this.set);

  final WoodpeckerSet set;

  @override
  ConsumerState<_SetOptions> createState() => _SetOptionsState();
}

class _SetOptionsState extends ConsumerState<_SetOptions> {
  late final _name = TextEditingController(text: widget.set.name);
  late WoodpeckerPlan _plan = widget.set.plan;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    ref
        .read(woodpeckerProvider.notifier)
        .change(widget.set.id, name: name.isEmpty ? widget.set.name : name, plan: _plan);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.setOptions),
      scrollable: true,
      insetPadding: const EdgeInsets.all(16),
      content: SizedBox(
        width: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: l10n.setName),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 24),
            PlanFields(_plan, onChanged: (plan) => setState(() => _plan = plan)),
            const Divider(height: 40),
            SettingTitle(l10n.forAllSets),
            const WoodpeckerSwitches(),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(onPressed: _save, child: Text(l10n.save)),
      ],
    );
  }
}

/// What holds for all sets. It counts at once.
class WoodpeckerSwitches extends ConsumerWidget {
  const WoodpeckerSwitches({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        for (final (provider, label) in [
          (woodpeckerGoesOnProvider, l10n.goOnByItself),
          (woodpeckerClockProvider, l10n.showWoodpeckerClock),
        ])
          SwitchTile(
            contentPadding: EdgeInsets.zero,
            title: Text(label),
            value: ref.watch(provider),
            onChanged: (isOn) => unawaited(ref.read(provider.notifier).select(isOn)),
          ),
      ],
    );
  }
}
