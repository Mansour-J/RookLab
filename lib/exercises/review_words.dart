import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_report.dart';

extension ReviewWords on ReviewedMove {
  /// Such as "9… b5 is a mistake".
  String headline(AppLocalizations l10n) => switch (judgement) {
    Judgement.blunder => l10n.isBlunder(node.numbered),
    Judgement.mistake => l10n.isMistake(node.numbered),
    Judgement.inaccuracy => l10n.isInaccuracy(node.numbered),
    null when isBest => l10n.isBestMove(node.numbered),
    null => l10n.isGoodMove(node.numbered),
  };

  /// What was missed, if there was something in particular.
  String? explanation(AppLocalizations l10n) {
    if (!isMissedChance) return null;
    if (before.score case MateScore(:final winner, :final moves) when winner == node.side) {
      return l10n.missedMate(winner.name, moves);
    }
    return l10n.letItPass;
  }

  Color color(ColorScheme colors) => switch (judgement) {
    Judgement.blunder => colors.blunder,
    Judgement.mistake => colors.mistake,
    Judgement.inaccuracy => colors.inaccuracy,
    null => colors.goodMove,
  };

  IconData get icon => switch (judgement) {
    Judgement.blunder => Icons.cancel,
    Judgement.mistake => Icons.error,
    Judgement.inaccuracy => Icons.help,
    null when isBest => Icons.star,
    null => Icons.check_circle,
  };
}
