import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_outcome.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/notation/game_outcome_words.dart';
import 'package:rooklab/notation/game_speed_words.dart';

/// One of the things that can be chosen about the games to show.
final class _Choice {
  _Choice(this.name, this.values, {required this.selected, required this.select});

  final String name;
  final Map<Object, String> values;

  /// Null for all games.
  final Object? selected;

  /// The filter with another value for this.
  final InsightFilter Function(Object? value) select;
}

/// What can be chosen about the games of [filter]. A page that is about one side only, whatever the result was, leaves
/// out what [isWhole] adds.
List<_Choice> _choicesOf(InsightFilter filter, AppLocalizations l10n, {required bool isWhole}) {
  final InsightFilter(:side, :speed, :period, :outcome) = filter;
  return [
    if (isWhole)
      _Choice(
        l10n.filterSide,
        {Side.white: l10n.white, Side.black: l10n.black},
        selected: side,
        select: (value) =>
            InsightFilter(side: value as Side?, speed: speed, period: period, outcome: outcome),
      ),
    _Choice(
      l10n.filterSpeed,
      {for (final speed in GameSpeed.values) speed: speed.label(l10n)},
      selected: speed,
      select: (value) =>
          InsightFilter(side: side, speed: value as GameSpeed?, period: period, outcome: outcome),
    ),
    _Choice(
      l10n.filterPeriod,
      {
        InsightPeriod.month: l10n.lastMonth,
        InsightPeriod.quarter: l10n.lastQuarter,
        InsightPeriod.year: l10n.lastYear,
      },
      selected: period == InsightPeriod.all ? null : period,
      select: (value) => InsightFilter(
        side: side,
        speed: speed,
        period: value as InsightPeriod? ?? InsightPeriod.all,
        outcome: outcome,
      ),
    ),
    if (isWhole)
      _Choice(
        l10n.filterOutcome,
        {for (final outcome in GameOutcome.values) outcome: outcome.label(l10n)},
        selected: outcome,
        select: (value) =>
            InsightFilter(side: side, speed: speed, period: period, outcome: value as GameOutcome?),
      ),
  ];
}

/// Leads to the choice of the games that count, and says how many things are chosen. The choice is the same on all pages
/// about the [group].
class GameFilterButton extends ConsumerWidget {
  const GameFilterButton(this.group, {super.key, this.isWhole = true});

  final GameGroup group;

  /// Whether the side and the result can be chosen too.
  final bool isWhole;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final choices = _choicesOf(ref.watch(insightFilterProvider(group)), l10n, isWhole: isWhole);
    final count = choices.where((it) => it.selected != null).length;
    final colors = Theme.of(context).colorScheme;
    return OutlinedButton.icon(
      onPressed: () => unawaited(_showFilter(context, group, isWhole: isWhole)),
      style: count == 0
          ? null
          : ButtonStyle(
              backgroundColor: WidgetStatePropertyAll(colors.primaryContainer),
              foregroundColor: WidgetStatePropertyAll(colors.onPrimaryContainer),
              iconColor: WidgetStatePropertyAll(colors.onPrimaryContainer),
            ),
      icon: const Icon(Icons.tune),
      label: Text(l10n.filtersSet(count)),
    );
  }
}

/// What is chosen, to see and to drop it. Takes no room if everything counts.
class GameFilterChips extends ConsumerWidget {
  const GameFilterChips(
    this.group, {
    super.key,
    this.isWhole = true,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 0),
  });

  final GameGroup group;

  /// See [GameFilterButton.isWhole].
  final bool isWhole;

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final chosen = [
      for (final choice in _choicesOf(
        ref.watch(insightFilterProvider(group)),
        l10n,
        isWhole: isWhole,
      ))
        if (choice.selected != null) choice,
    ];
    if (chosen.isEmpty) return const SizedBox();
    return Padding(
      padding: padding,
      child: Wrap(
        spacing: 8,
        children: [
          for (final choice in chosen)
            InputChip(
              label: Text(choice.values[choice.selected]!),
              onDeleted: () {
                ref.read(insightFilterProvider(group).notifier).select(choice.select(null));
                SelectionFeedback.give(context);
              },
              deleteButtonTooltipMessage: l10n.removeFilter,
            ),
        ],
      ),
    );
  }
}

/// From the bottom on phones held upright, where a thumb is, and otherwise in the middle.
Future<void> _showFilter(BuildContext context, GameGroup group, {required bool isWhole}) {
  final l10n = AppLocalizations.of(context);
  if (WindowSize.of(context) != WindowSize.compact) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.filter),
        scrollable: true,
        content: SizedBox(width: 400, child: _Choices(group, isWhole: isWhole)),
        actions: [
          _Clear(group),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close)),
        ],
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    // In front of the main navigation, like every dialog.
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(l10n.filter, style: Theme.of(context).textTheme.titleLarge),
                  ),
                ),
                _Clear(group),
              ],
            ),
            Flexible(
              child: SingleChildScrollView(child: _Choices(group, isWhole: isWhole)),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close)),
          ],
        ),
      ),
    ),
  );
}

class _Clear extends ConsumerWidget {
  const _Clear(this.group);

  final GameGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) => TextButton(
    onPressed: ref.watch(insightFilterProvider(group)).isActive
        ? () => ref.read(insightFilterProvider(group).notifier).select(const InsightFilter())
        : null,
    child: Text(AppLocalizations.of(context).clearFilter),
  );
}

class _Choices extends ConsumerWidget {
  const _Choices(this.group, {required this.isWhole});

  final GameGroup group;
  final bool isWhole;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final filter = ref.watch(insightFilterProvider(group));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final choice in _choicesOf(filter, l10n, isWhole: isWhole)) ...[
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Semantics(
              header: true,
              child: Text(choice.name, style: Theme.of(context).textTheme.titleSmall),
            ),
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final MapEntry(key: value, value: label) in choice.values.entries)
                ChoiceChip(
                  label: Text(label),
                  selected: value == choice.selected,
                  // A second tap takes it back.
                  onSelected: (isSelected) {
                    ref
                        .read(insightFilterProvider(group).notifier)
                        .select(choice.select(isSelected ? value : null));
                    SelectionFeedback.give(context);
                  },
                ),
            ],
          ),
        ],
      ],
    );
  }
}
