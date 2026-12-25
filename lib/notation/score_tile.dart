import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/notation/score_words.dart';

/// A score, on the colour of the side that is better.
class ScoreTile extends StatelessWidget {
  const ScoreTile(this.score, {super.key});

  final Score score;

  @override
  Widget build(BuildContext context) {
    final isWhite = switch (score) {
      PawnScore(:final centipawns) => centipawns >= 0,
      MateScore(:final winner) => winner == Side.white,
    };
    return Container(
      constraints: BoxConstraints(minWidth: MediaQuery.textScalerOf(context).scale(48)),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: isWhite ? EvaluationBar.white : EvaluationBar.black,
        borderRadius: const BorderRadius.all(Radius.circular(6)),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Text(
        score.notation,
        semanticsLabel: score.inWords(AppLocalizations.of(context)),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: isWhite ? EvaluationBar.black : EvaluationBar.white,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}
