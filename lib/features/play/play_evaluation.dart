import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/notation/score_tile.dart';
import 'package:rooklab/notation/score_words.dart';

/// Who is better in the position that the user looks at.
class PlayEvaluationBar extends ConsumerWidget {
  const PlayEvaluationBar({super.key, required this.isAlone});

  /// Whether there is no number. Then the bar has to say to screen readers what it shows.
  final bool isAlone;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playProvider);
    if (state == null) return const SizedBox();
    final score = state.coach.scoreOf(state.game);
    return Semantics(
      container: true,
      label: isAlone ? score?.inWords(AppLocalizations.of(context)) : null,
      child: EvaluationBar(score: score, orientation: state.setup.below),
    );
  }
}

/// The same as a number, once it is known.
class PlayEvaluationNumber extends ConsumerWidget {
  const PlayEvaluationNumber({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(playProvider.select((state) => state?.coach.scoreOf(state.game)))) {
        final score? => ScoreTile(score),
        null => const SizedBox(),
      };
}
