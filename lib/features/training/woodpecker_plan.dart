import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/setting_title.dart';
import 'package:rooklab/design/step_slider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/woodpecker_table.dart';

const _cycles = [3, 4, 5, 6, 7, 8, 9, 10, 12, 15];
const _goals = [null, 90, 80, 70, 60, 50];
const _breaks = [0, 1, 2, 3, 4, 5, 7, 10, 14];

/// How often the user wants to go through a set.
class CyclesSlider extends StatelessWidget {
  const CyclesSlider(this.plan, {super.key, this.hasTitle = true, required this.onChanged});

  final WoodpeckerPlan plan;

  /// Whether it says what it is about, which can stand above it already.
  final bool hasTitle;

  final ValueChanged<WoodpeckerPlan> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return StepSlider(
      steps: _cycles,
      selected: plan.cycles,
      labelOf: l10n.planCycles,
      titleOf: (cycles) => hasTitle
          ? SettingTitle(l10n.cyclesTitle, value: '$cycles', explanation: l10n.aboutCycles)
          : SettingTitle(l10n.planCycles(cycles), explanation: l10n.aboutCycles),
      onSelected: (cycles) => onChanged((
        cycles: cycles,
        goal: plan.goal,
        breakDays: plan.breakDays,
        order: plan.order,
      )),
    );
  }
}

/// How a set is trained.
class PlanFields extends StatelessWidget {
  const PlanFields(this.plan, {super.key, this.hasCycles = true, required this.onChanged});

  final WoodpeckerPlan plan;

  /// Whether it asks for the number of cycles, which can stand somewhere else.
  final bool hasCycles;

  final ValueChanged<WoodpeckerPlan> onChanged;

  void _change({(int?,)? goal, int? breakDays, CycleOrder? order}) => onChanged((
    cycles: plan.cycles,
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
        if (hasCycles) CyclesSlider(plan, onChanged: onChanged),
        StepSlider(
          steps: _goals,
          selected: plan.goal,
          labelOf: goalInWords,
          titleOf: (goal) => SettingTitle(l10n.goalMark, value: goalInWords(goal)),
          onSelected: (goal) => _change(goal: (goal,)),
        ),
        StepSlider(
          steps: _breaks,
          selected: plan.breakDays,
          labelOf: l10n.planBreak,
          titleOf: (days) => SettingTitle(l10n.breakTitle, value: l10n.planBreak(days)),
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
