import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_sign.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/marks/mark.dart';

/// How a kind of mark is called and drawn.
extension MarkLook on MarkKind {
  static const _threat = Color(0xFFB3261E);
  static const _keyElement = Color(0xFF1B3FA6);

  String title(AppLocalizations l10n) => switch (this) {
    MarkKind.undefended => l10n.markUndefended,
    MarkKind.mateThreat => l10n.markMateThreat,
    MarkKind.discoveredAttack => l10n.markDiscoveredAttack,
    MarkKind.bestMove => l10n.markBestMove,
    MarkKind.pin => l10n.markPin,
    MarkKind.kingInReach => l10n.markKingInReach,
    MarkKind.unsupported => l10n.markUnsupported,
    MarkKind.backwardPawn => l10n.markBackwardPawn,
    MarkKind.isolatedPawn => l10n.markIsolatedPawn,
    MarkKind.passedPawn => l10n.markPassedPawn,
    MarkKind.mobility => l10n.markMobility,
    MarkKind.trapped => l10n.markTrapped,
  };

  String meaning(AppLocalizations l10n) => switch (this) {
    MarkKind.undefended => l10n.explainUndefended,
    MarkKind.mateThreat => l10n.explainMateThreat,
    MarkKind.discoveredAttack => l10n.explainDiscoveredAttack,
    MarkKind.bestMove => l10n.explainMarkBestMove,
    MarkKind.pin => l10n.explainPin,
    MarkKind.kingInReach => l10n.explainKingInReach,
    MarkKind.unsupported => l10n.explainUnsupported,
    MarkKind.backwardPawn => l10n.explainBackwardPawn,
    MarkKind.isolatedPawn => l10n.explainIsolatedPawn,
    MarkKind.passedPawn => l10n.explainPassedPawn,
    MarkKind.mobility => l10n.explainMobility,
    MarkKind.trapped => l10n.explainTrapped,
  };

  Color get color => MarkKind.threats.contains(this) ? _threat : _keyElement;

  /// Its sign. The one for mobility says how many squares there are.
  BoardSign sign({int count = 0}) => switch (this) {
    // As in written moves.
    MarkKind.undefended => BoardSign.icon(Icons.close, color),
    MarkKind.mateThreat => BoardSign.icon(Icons.tag, color),
    MarkKind.kingInReach => BoardSign.icon(Icons.add, color),
    MarkKind.mobility => BoardSign.text('$count', color),
    MarkKind.discoveredAttack => BoardSign.icon(Icons.bolt, color),
    MarkKind.bestMove => BoardSign.icon(Icons.north_east, color),
    MarkKind.pin => BoardSign.icon(Icons.push_pin, color),
    MarkKind.unsupported => BoardSign.icon(Icons.link_off, color),
    MarkKind.backwardPawn => BoardSign.icon(Icons.anchor, color),
    MarkKind.isolatedPawn => BoardSign.icon(Icons.fiber_manual_record, color),
    MarkKind.passedPawn => BoardSign.icon(Icons.flag, color),
    MarkKind.trapped => BoardSign.icon(Icons.lock, color),
  };
}
