import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_outcome.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/design/filter_menu.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/notation/game_outcome_words.dart';
import 'package:rooklab/notation/game_speed_words.dart';

/// Chooses which games count.
class InsightFilters extends ConsumerWidget {
  const InsightFilters(this.group, {super.key, this.hasSide = true, this.hasOutcome = true});

  final GameGroup group;

  /// Whether the side can be chosen here.
  final bool hasSide;

  /// Whether the result can be chosen here.
  final bool hasOutcome;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final InsightFilter(:side, :speed, :period, :outcome) = ref.watch(insightFilterProvider(group));
    void select(InsightFilter filter) =>
        ref.read(insightFilterProvider(group).notifier).select(filter);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (hasSide)
            FilterMenu<Side>(
              label: l10n.anySide,
              values: {Side.white: l10n.white, Side.black: l10n.black},
              selected: side,
              onSelected: (side) =>
                  select(InsightFilter(side: side, speed: speed, period: period, outcome: outcome)),
            ),
          FilterMenu<GameSpeed>(
            label: l10n.anySpeed,
            values: {for (final speed in GameSpeed.values) speed: speed.label(l10n)},
            selected: speed,
            onSelected: (speed) =>
                select(InsightFilter(side: side, speed: speed, period: period, outcome: outcome)),
          ),
          FilterMenu<InsightPeriod>(
            label: l10n.allTime,
            values: {
              InsightPeriod.month: l10n.lastMonth,
              InsightPeriod.quarter: l10n.lastQuarter,
              InsightPeriod.year: l10n.lastYear,
            },
            selected: period == InsightPeriod.all ? null : period,
            onSelected: (period) => select(
              InsightFilter(
                side: side,
                speed: speed,
                period: period ?? InsightPeriod.all,
                outcome: outcome,
              ),
            ),
          ),
          if (hasOutcome)
            FilterMenu<GameOutcome>(
              label: l10n.anyOutcome,
              values: {for (final outcome in GameOutcome.values) outcome: outcome.label(l10n)},
              selected: outcome,
              onSelected: (outcome) =>
                  select(InsightFilter(side: side, speed: speed, period: period, outcome: outcome)),
            ),
        ],
      ),
    );
  }
}
