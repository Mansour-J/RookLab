import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/training/progress_parts.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/training.dart';

/// How many of the mistakes from their own games the user knows by now. Nothing at all without any.
class KnownMistakes extends ConsumerWidget {
  const KnownMistakes({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(trainingProvider);
    final count = state.reviews(TrainingKind.mistake).length;
    return count == 0
        ? const SizedBox()
        : StatisticsRow(l10n.yourMistakes, l10n.solvedOf(state.known(TrainingKind.mistake), count));
  }
}

/// How accurate the user was in each of their analysed games, the oldest first.
final ownAccuraciesProvider = Provider.autoDispose<List<({DateTime? at, double value})>>((ref) {
  final all = [
    // The list has the latest first.
    for (final game in ref.watch(gameLibraryProvider).reversed)
      if (game.userSide case final side?)
        if (side == Side.white ? game.whiteAccuracy : game.blackAccuracy case final accuracy?)
          (at: _dayIn(game.date), value: accuracy),
  ];
  // They can have been added in any order.
  if (all.every((it) => it.at != null)) all.sort((a, b) => a.at!.compareTo(b.at!));
  return List.unmodifiable(all);
});

/// Null if a [date] in PGN is not known, or only in part.
DateTime? _dayIn(String? date) => DateTime.tryParse('${date?.replaceAll('.', '-')}');

/// The accuracy of the user in their games, and how it changed. Nothing at all with fewer than two games.
class GamesAccuracy extends ConsumerWidget {
  const GamesAccuracy({super.key});

  /// More than this says nothing about today, and does not fit.
  static const _maxPoints = 200;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(ownAccuraciesProvider);
    if (all.length < 2) return const SizedBox();
    final l10n = AppLocalizations.of(context);
    final average = all.fold(0.0, (sum, it) => sum + it.value) / all.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StatisticsRow(l10n.gamesAccuracy, l10n.accuracyOf('${average.round()}')),
        const SizedBox(height: 8),
        DatedChart(
          all.sublist(math.max(0, all.length - _maxPoints)),
          description: l10n.accuracyChartDescription,
          minRange: 20,
          max: 100,
        ),
      ],
    );
  }
}
