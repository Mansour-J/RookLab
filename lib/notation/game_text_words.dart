import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/l10n/app_localizations.dart';

extension GameTextWords on GameTextException {
  String explain(AppLocalizations l10n) => switch (this) {
    NoGameInText() => l10n.noGameInText,
    UnsupportedVariant(:final name) => l10n.unsupportedVariant(name),
    UnknownNotation(:final word) => l10n.unknownNotation(word),
    InvalidPosition(:final problem) => switch (problem) {
      PositionProblem.format => l10n.invalidFenFormat,
      PositionProblem.board => l10n.invalidFenBoard,
      PositionProblem.sideToMove => l10n.invalidFenSideToMove,
      PositionProblem.castlingRights => l10n.invalidFenCastlingRights,
      PositionProblem.enPassantSquare => l10n.invalidFenEnPassantSquare,
      PositionProblem.moveCounters => l10n.invalidFenMoveCounters,
      PositionProblem.kings => l10n.invalidPositionKings,
      PositionProblem.oppositeCheck => l10n.invalidPositionOppositeCheck,
      PositionProblem.pawnsOnLastRank => l10n.invalidPositionPawns,
    },
  };
}
