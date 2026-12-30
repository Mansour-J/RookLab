import 'package:dartchess/dartchess.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/l10n/app_localizations.dart';

extension ScoreWords on Score {
  /// As players write it: `+0.4` in pawns, `#−3` when Black mates in three moves, or `#` once it is mate.
  /// `+−` means that White wins for sure, and nobody has counted the moves.
  String get notation {
    switch (this) {
      case PawnScore(winner: final winner?):
        return winner == Side.white ? '+−' : '−+';
      case PawnScore(:final centipawns):
        final pawns = (centipawns.abs() / 100).toStringAsFixed(1);
        if (pawns == '0.0') return pawns;
        return '${centipawns > 0 ? '+' : '−'}$pawns';
      case MateScore(moves: 0):
        return '#';
      case MateScore(:final winner, :final moves):
        return '#${winner == Side.white ? '' : '−'}$moves';
    }
  }

  /// What it means, for those who do not think in numbers.
  String inWords(AppLocalizations l10n) => switch (this) {
    MateScore(moves: 0) => l10n.endingCheckmate,
    MateScore(winner: Side.white, :final moves) => l10n.whiteMates(moves),
    MateScore(winner: Side.black, :final moves) => l10n.blackMates(moves),
    PawnScore(winner: Side.white) => l10n.tableWinForWhite,
    PawnScore(winner: Side.black) => l10n.tableWinForBlack,
    PawnScore(centipawns: > -40 && < 40) => l10n.positionIsEqual,
    PawnScore(centipawns: >= 250) => l10n.whiteWinning,
    PawnScore(centipawns: >= 100) => l10n.whiteBetter,
    PawnScore(centipawns: > 0) => l10n.whiteSlightlyBetter,
    PawnScore(centipawns: <= -250) => l10n.blackWinning,
    PawnScore(centipawns: <= -100) => l10n.blackBetter,
    PawnScore() => l10n.blackSlightlyBetter,
  };
}
