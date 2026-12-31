import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/picture_card.dart';
import 'package:rooklab/features/training/own_games_words.dart';
import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/features/training/start_card.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/training.dart';

/// How many of the mistakes from their own games the user should repeat, and how many of them they know by now.
class MistakesCard extends ConsumerWidget {
  const MistakesCard({
    super.key,
    this.shape = CardShape.small,
    this.boardSize = 88,
    required this.analyse,
  });

  final CardShape shape;
  final double boardSize;

  /// Leads to more mistakes. There is no other way to them than to have games analysed.
  final Widget analyse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(trainingProvider);
    final due = ref.watch(duePartProvider(DuePart.mistakes));
    final all = state.reviews(TrainingKind.mistake);
    if (all.isEmpty) {
      return PictureCard(
        title: l10n.yourMistakes,
        titleSize: 19,
        text: l10n.noMistakesYet,
        button: analyse,
      );
    }
    final inAll = l10n.mistakesInAll(all.length, state.known(TrainingKind.mistake));
    if (due.isEmpty) {
      final days = [
        for (final review in all)
          if (review.dueAt case final dueAt?) daysBetween(state.today, dueAt),
      ]..sort();
      return PictureCard(
        title: l10n.dueCount(0),
        titleSize: 19,
        text: [
          '$inAll.',
          // A game can be missing, and then its mistakes are due and cannot be repeated.
          if (days.firstOrNull case final next? when next > 0)
            '${l10n.comesBackCount(days.where((it) => it == next).length, whenInWords(l10n, next))}.',
        ].join(' '),
        button: analyse,
      );
    }
    return PictureCard(
      shape: shape,
      picture: DueBoard(due.first, size: boardSize),
      title: l10n.mistakesToRepeat(due.length),
      titleSize: shape == CardShape.small ? 19 : 24,
      text: inAll,
      button: StartButton(() => context.go(repeatMistakesLocation)),
    );
  }
}
