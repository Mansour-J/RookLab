import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/exercises/practice_view.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/training.dart';

/// The mistakes from the user's own games that are due.
class MistakesScreen extends ConsumerStatefulWidget {
  const MistakesScreen({super.key});

  @override
  ConsumerState<MistakesScreen> createState() => _MistakesScreenState();
}

class _MistakesScreenState extends ConsumerState<MistakesScreen> {
  /// More than this at once is no longer training.
  static const _maxMistakes = 20;

  /// What is due when the page opens. The list does not change while the user works on it.
  late final List<Mistake> _mistakes = [
    for (final review in ref.read(trainingProvider).due(TrainingKind.mistake).take(_maxMistakes))
      ?ref.read(trainingProvider.notifier).readMistake(review),
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_mistakes.isEmpty) {
      final hasAny = ref.watch(trainingProvider).reviews(TrainingKind.mistake).isNotEmpty;
      return TrainingPage(
        title: l10n.yourMistakes,
        child: hasAny
            ? TrainingMessage(l10n.nothingDue)
            : TrainingMessage(
                l10n.noMistakesYet,
                icon: Icons.replay,
                action: FilledButton(
                  onPressed: () => context.go('/games'),
                  child: Text(l10n.destinationGames),
                ),
              ),
      );
    }
    return PracticeView(
      moments: [
        for (final mistake in _mistakes)
          (
            move: mistake.move,
            limit: mistake.report.limit,
            title: mistake.source.game.tags.players ?? l10n.game,
          ),
      ],
      onFinished: (index, {required isSolved}) {
        ref
            .read(trainingProvider.notifier)
            .finishReview(TrainingKind.mistake, _mistakes[index].review, isSolved: isSolved);
        ref.read(countProvider)(Event.exerciseFinish(TrainingKind.mistake, isSolved: isSolved));
      },
      onClose: () => context.go('/training'),
    );
  }
}
