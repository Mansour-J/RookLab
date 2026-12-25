import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// A fact about the game, with an explanation for those who do not know the rule behind it.
typedef StatusDetail = ({String text, String? explanation});

extension GameStatusText on GameStatus {
  /// Whose turn it is, or who won.
  String headline(AppLocalizations l10n) => switch (this) {
    GameOngoing(turn: Side.white) => l10n.whiteToMove,
    GameOngoing(turn: Side.black) => l10n.blackToMove,
    GameOver(winner: Side.white) => l10n.whiteWins,
    GameOver(winner: Side.black) => l10n.blackWins,
    GameOver(winner: null) => l10n.draw,
  };

  /// What else there is to know: how the game ended, or what the player to move should be aware of.
  List<StatusDetail> details(AppLocalizations l10n) => switch (this) {
    GameOver(:final ending) => [
      switch (ending) {
        GameEnding.checkmate => (text: l10n.endingCheckmate, explanation: null),
        GameEnding.stalemate => (text: l10n.endingStalemate, explanation: l10n.explainStalemate),
        GameEnding.insufficientMaterial => (
          text: l10n.endingInsufficientMaterial,
          explanation: l10n.explainInsufficientMaterial,
        ),
        GameEnding.fivefoldRepetition => (
          text: l10n.endingFivefoldRepetition,
          explanation: l10n.explainFivefoldRepetition,
        ),
        GameEnding.seventyFiveMoveRule => (
          text: l10n.endingSeventyFiveMoveRule,
          explanation: l10n.explainSeventyFiveMoveRule,
        ),
      },
    ],
    GameOngoing(:final isCheck, :final drawClaims) => [
      if (isCheck) (text: l10n.check, explanation: null),
      for (final claim in drawClaims)
        switch (claim) {
          DrawClaim.threefoldRepetition => (
            text: l10n.claimThreefoldRepetition,
            explanation: l10n.explainThreefoldRepetition,
          ),
          DrawClaim.fiftyMoveRule => (
            text: l10n.claimFiftyMoveRule,
            explanation: l10n.explainFiftyMoveRule,
          ),
        },
    ],
  };
}
