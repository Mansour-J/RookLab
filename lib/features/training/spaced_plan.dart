import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/setting_title.dart';
import 'package:rooklab/design/step_slider.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/memory.dart';

const _daily = [2, 3, 5, 8, 10, 15, 20, 25, 30, 40];
const _inOneGo = [5, 10, 15, 20, 30, 40, 50, 75, 100];
const _recalls = [80, 82, 85, 88, 90, 92];
const _quick = [3, 5, 8, 10, 15, 20, 30];
const _slow = [30, 45, 60, 90, 120, 180, 300];
const _limits = [30, 60, 90, 120, 180, 300, 600, null];
const _longest = [30, 60, 90, 180, 365, 730, null];
const _slips = [3, 4, 5, 6, 8, 10, 12, 15];

/// The [plan] with about so many puzzles on a day. New ones only begin while one training has room for them, so it has to
/// be long enough.
SpacedPlan _withDaily(SpacedPlan plan, int daily) {
  final other = withDaily(plan, daily);
  return other.inOneGo >= daily
      ? other
      : other.change(inOneGo: _inOneGo.firstWhere((count) => count >= daily));
}

/// How much there is to do on a day. How many puzzles are learned at the same time follows from that.
class DailySlider extends StatelessWidget {
  const DailySlider(this.plan, {super.key, this.hasTitle = true, required this.onChanged});

  final SpacedPlan plan;

  /// Whether it says what it is about, which can stand above it already.
  final bool hasTitle;

  final ValueChanged<SpacedPlan> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final now = dailyWith(plan);
    final (:least, :most) = dailyLimits(plan);
    return StepSlider(
      // What was chosen before may lie between them.
      steps: {for (final daily in _daily) daily.clamp(least, most), now}.toList()..sort(),
      selected: now,
      labelOf: l10n.dailyValue,
      titleOf: (daily) {
        final atOnce = daily == now ? plan.atOnce : withDaily(plan, daily).atOnce;
        final explanation = l10n.aboutDaily(atOnce);
        return hasTitle
            ? SettingTitle(l10n.dailyTitle, value: l10n.dailyValue(daily), explanation: explanation)
            : SettingTitle(l10n.dailyValue(daily), explanation: explanation);
      },
      onSelected: (daily) {
        if (daily != now) onChanged(_withDaily(plan, daily));
      },
    );
  }
}

/// What matters most about how a set is trained.
class SpacedPlanFields extends StatelessWidget {
  const SpacedPlanFields(this.plan, {super.key, this.hasDaily = true, required this.onChanged});

  final SpacedPlan plan;

  /// Whether it asks how much there is on a day, which can stand somewhere else.
  final bool hasDaily;

  final ValueChanged<SpacedPlan> onChanged;

  /// Whoever wants to remember more should not get more to do on a day than they have chosen.
  SpacedPlan _withRecall(int recall) =>
      recall == plan.recall ? plan : withDaily(plan.change(recall: recall), dailyWith(plan));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        if (hasDaily) DailySlider(plan, onChanged: onChanged),
        StepSlider(
          steps: _inOneGo,
          selected: plan.inOneGo,
          labelOf: l10n.puzzlesInSet,
          titleOf: (count) => SettingTitle(l10n.inOneGoTitle, value: l10n.puzzlesInSet(count)),
          onSelected: (count) => onChanged(plan.change(inOneGo: count)),
        ),
        StepSlider(
          steps: _recalls,
          selected: plan.recall,
          labelOf: l10n.recallAimValue,
          titleOf: (recall) {
            final [first, second, third, fourth] = breaksWith(plan.change(recall: recall), 4);
            return SettingTitle(
              l10n.recallAimTitle,
              value: l10n.recallAimValue(recall),
              explanation: l10n.aboutRecallAim(l10n.breaksList(first, second, third, fourth)),
            );
          },
          onSelected: (recall) => onChanged(_withRecall(recall)),
        ),
      ],
    );
  }
}

/// All the rest, for somebody who knows why.
class MoreSpacedPlanFields extends StatelessWidget {
  const MoreSpacedPlanFields(this.plan, {super.key, required this.onChanged});

  final SpacedPlan plan;
  final ValueChanged<SpacedPlan> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    String time(int seconds) => Duration(seconds: seconds).inWholeWords(l10n);
    String limit(int? seconds) =>
        seconds == null ? l10n.neverByTime : l10n.moreThanTime(time(seconds));
    String longest(int? days) => switch (days) {
      null => l10n.noLongest,
      < 365 => l10n.monthsLong(days ~/ 30),
      _ => l10n.yearsLong(days ~/ 365),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        SettingTitle(l10n.daysOffTitle, explanation: l10n.aboutDaysOff),
        _DaysOff(plan.daysOff, onChanged: (days) => onChanged(plan.change(daysOff: days))),
        const SizedBox(height: 12),
        SettingTitle(l10n.dueOrderTitle),
        ChoiceBar(
          choices: [
            (value: DueOrder.weakestFirst, label: l10n.dueWeakest, icon: null),
            (value: DueOrder.shuffled, label: l10n.dueShuffled, icon: null),
            (value: DueOrder.easiestFirst, label: l10n.dueEasiest, icon: null),
          ],
          selected: plan.order,
          onSelected: (order) => onChanged(plan.change(order: order)),
        ),
        const SizedBox(height: 12),
        SettingTitle(l10n.newPlaceTitle),
        ChoiceBar(
          choices: [
            (value: NewPlace.last, label: l10n.newLast, icon: null),
            (value: NewPlace.first, label: l10n.newFirst, icon: null),
            (value: NewPlace.between, label: l10n.newBetween, icon: null),
          ],
          selected: plan.newPlace,
          onSelected: (place) => onChanged(plan.change(newPlace: place)),
        ),
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(l10n.speedTitle, style: Theme.of(context).textTheme.titleLarge),
        ),
        const SizedBox(height: 4),
        StepSlider(
          steps: _quick,
          selected: plan.quick,
          labelOf: (seconds) => l10n.upToTime(time(seconds)),
          titleOf: (seconds) => SettingTitle(
            l10n.quickTitle,
            value: l10n.upToTime(time(seconds)),
            explanation: l10n.aboutQuick,
          ),
          onSelected: (seconds) => onChanged(plan.change(quick: seconds)),
        ),
        StepSlider(
          steps: _slow,
          selected: plan.slow,
          labelOf: (seconds) => l10n.moreThanTime(time(seconds)),
          titleOf: (seconds) => SettingTitle(
            l10n.slowTitle,
            value: l10n.moreThanTime(time(seconds)),
            explanation: l10n.aboutSlow,
          ),
          onSelected: (seconds) => onChanged(plan.change(slow: seconds)),
        ),
        StepSlider(
          steps: _limits,
          selected: plan.limit,
          labelOf: limit,
          titleOf: (seconds) => SettingTitle(
            l10n.limitTitle,
            value: limit(seconds),
            explanation: seconds == null ? null : l10n.aboutLimit,
          ),
          onSelected: (seconds) => onChanged(plan.change(limit: (seconds,))),
        ),
        const SizedBox(height: 12),
        StepSlider(
          steps: _longest,
          selected: plan.longest,
          labelOf: longest,
          titleOf: (days) => SettingTitle(l10n.longestTitle, value: longest(days)),
          onSelected: (days) => onChanged(plan.change(longest: (days,))),
        ),
        StepSlider(
          steps: _slips,
          selected: plan.slips,
          labelOf: l10n.slipsValue,
          titleOf: (count) => SettingTitle(l10n.slipsTitle, value: l10n.slipsValue(count)),
          onSelected: (count) => onChanged(plan.change(slips: count)),
        ),
        SwitchTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.leavesOut),
          value: plan.leavesOut,
          onChanged: (isOn) => onChanged(plan.change(leavesOut: isOn)),
        ),
      ],
    );
  }
}

/// The days of the week on which nothing comes back.
class _DaysOff extends StatelessWidget {
  const _DaysOff(this.days, {required this.onChanged});

  final List<int> days;
  final ValueChanged<List<int>> onChanged;

  @override
  Widget build(BuildContext context) {
    // Any week will do. This one begins on the first of the month.
    final names = DateFormat.EEEE(Localizations.localeOf(context).toString());
    return Wrap(
      spacing: 8,
      runSpacing: 4,
      children: [
        for (var day = DateTime.monday; day <= DateTime.sunday; day++)
          FilterChip(
            label: Text(names.format(DateTime(2027, 2, day))),
            selected: days.contains(day),
            // One day has to stay.
            onSelected: !days.contains(day) && days.length == DateTime.daysPerWeek - 1
                ? null
                : (isOff) {
                    onChanged([
                      for (var other = DateTime.monday; other <= DateTime.sunday; other++)
                        if (other == day ? isOff : days.contains(other)) other,
                    ]);
                    SelectionFeedback.give(context);
                  },
          ),
      ],
    );
  }
}
