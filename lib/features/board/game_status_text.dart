import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/l10n/app_localizations.dart';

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
  List<String> details(AppLocalizations l10n) => switch (this) {
    GameOver(:final ending) => [
      switch (ending) {
        GameEnding.checkmate => l10n.endingCheckmate,
        GameEnding.stalemate => l10n.endingStalemate,
        GameEnding.insufficientMaterial => l10n.endingInsufficientMaterial,
        GameEnding.fivefoldRepetition => l10n.endingFivefoldRepetition,
        GameEnding.seventyFiveMoveRule => l10n.endingSeventyFiveMoveRule,
      },
    ],
    GameOngoing(:final isCheck, :final drawClaims) => [
      if (isCheck) l10n.check,
      for (final claim in drawClaims)
        switch (claim) {
          DrawClaim.threefoldRepetition => l10n.claimThreefoldRepetition,
          DrawClaim.fiftyMoveRule => l10n.claimFiftyMoveRule,
        },
    ],
  };
}
