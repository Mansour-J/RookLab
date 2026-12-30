import 'package:rooklab/chess/game_outcome.dart';
import 'package:rooklab/l10n/app_localizations.dart';

extension GameOutcomeWords on GameOutcome {
  String label(AppLocalizations l10n) => switch (this) {
    GameOutcome.won => l10n.outcomeWon,
    GameOutcome.lost => l10n.outcomeLost,
    GameOutcome.drawn => l10n.outcomeDrawn,
  };
}
