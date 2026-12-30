import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/exercises/practice_view.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/training.dart';

/// The mistakes from the user's own games that are due.
class MistakesScreen extends ConsumerStatefulWidget {
  const MistakesScreen({super.key, required this.whoAreYou});

  /// Finds out whose games are those of the user. The training does not know the feature that has the players.
  final Widget whoAreYou;

  @override
  ConsumerState<MistakesScreen> createState() => _MistakesScreenState();
}

class _MistakesScreenState extends ConsumerState<MistakesScreen> {
  /// What the user works on. The list does not change in the meantime.
  late List<Mistake> _mistakes = _read();

  /// Goes up with each new list.
  int _round = 0;

  List<Mistake> _read() => [
    for (final due in ref.read(dueProvider).whereType<DueMistake>().take(maxAtOnce))
      ?ref.read(trainingProvider.notifier).readMistake(due.review),
  ];

  void _goOn() => setState(() {
    _mistakes = _read();
    _round++;
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Those that are done are not due any more.
    final due = ref.watch(dueProvider).whereType<DueMistake>().toSet();
    // The first ones may come while the page is open, because the user has just said who they are.
    if (_mistakes.isEmpty && due.isNotEmpty) _mistakes = _read();
    if (_mistakes.isEmpty) {
      final hasAny = ref.watch(trainingProvider).reviews(TrainingKind.mistake).isNotEmpty;
      return TrainingPage(
        title: l10n.yourMistakes,
        child: hasAny
            ? TrainingMessage(l10n.nothingDue)
            : TrainingMessage(l10n.noMistakesYet, icon: Icons.replay, action: widget.whoAreYou),
      );
    }
    final later = due.difference({for (final it in _mistakes) DueMistake(it.review)}).length;
    final more = math.min(later, maxAtOnce);
    return PracticeView(
      key: ValueKey(_round),
      moments: [for (final mistake in _mistakes) momentOf(mistake, l10n)],
      subtitleOf: later == 0
          ? null
          : (number) => l10n.mistakeNumberAndLater(number, _mistakes.length, later),
      onFinished: (index, outcome) {
        ref
            .read(trainingProvider.notifier)
            .finishReview(
              TrainingKind.mistake,
              _mistakes[index].review,
              isSolved: outcome.isSolved,
            );
        ref.read(countProvider)(
          Event.exerciseFinish(TrainingKind.mistake, isSolved: outcome.isSolved),
        );
      },
      lastLabel: more == 0 ? null : l10n.goOnWith(more),
      onThrough: more == 0 ? null : _goOn,
      onClose: () => context.go('/training'),
    );
  }
}
