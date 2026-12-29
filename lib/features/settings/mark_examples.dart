import 'package:dartchess/dartchess.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/marks/mark.dart';

/// A position that shows what a kind of mark means, for people who have never heard of it.
extension MarkExample on MarkKind {
  String get exampleFen => switch (this) {
    MarkKind.undefended => '3r2k1/5p1p/6pb/8/3N4/4R1P1/P4P1P/6K1 w - - 0 1',
    MarkKind.mateThreat => '3r4/1Q3pkp/6p1/8/8/8/P4PPP/6K1 w - - 0 1',
    MarkKind.discoveredAttack => '4r1k1/pp1b1ppp/8/8/4n3/8/PP2QPPP/R6K w - - 0 1',
    MarkKind.bestMove => '6k1/pp2qppp/8/4n3/8/6P1/PP1Q1P1P/3R2K1 w - - 0 1',
    MarkKind.pin => '6k1/pp3ppp/8/3p4/1b1P4/2N1P3/PP3PPP/4K3 w - - 0 1',
    MarkKind.kingInReach => '6k1/pp3pp1/7p/8/8/8/PP3PPP/4R1K1 w - - 0 1',
    MarkKind.unsupported => '5rk1/pp3ppp/2n1p3/3p2B1/3P4/2N1P3/PP3PPP/5RK1 w - - 0 1',
    MarkKind.backwardPawn => '6k1/p4ppp/1p1p4/2p1p3/2P1P3/1P6/P4PPP/6K1 w - - 0 1',
    MarkKind.isolatedPawn => '6k1/pp3ppp/4p3/8/3P4/8/PP3PPP/6K1 w - - 0 1',
    MarkKind.passedPawn => '6k1/pp3ppp/8/3P4/8/8/PP3PPP/6K1 w - - 0 1',
    MarkKind.mobility => '6k1/5p1p/6p1/3N4/8/8/5PPP/n5K1 w - - 0 1',
    MarkKind.trapped => '6k1/5ppp/8/8/8/1P6/b1P2PPP/2K5 b - - 0 1',
  };

  /// What there is to see in it.
  String example(AppLocalizations l10n) => switch (this) {
    MarkKind.undefended => l10n.exampleUndefended,
    MarkKind.mateThreat => l10n.exampleMateThreat,
    MarkKind.discoveredAttack => l10n.exampleDiscoveredAttack,
    MarkKind.bestMove => l10n.exampleMarkBestMove,
    MarkKind.pin => l10n.examplePin,
    MarkKind.kingInReach => l10n.exampleKingInReach,
    MarkKind.unsupported => l10n.exampleUnsupported,
    MarkKind.backwardPawn => l10n.exampleBackwardPawn,
    MarkKind.isolatedPawn => l10n.exampleIsolatedPawn,
    MarkKind.passedPawn => l10n.examplePassedPawn,
    MarkKind.mobility => l10n.exampleMobility,
    MarkKind.trapped => l10n.exampleTrapped,
  };
}

/// The best move of Black in the example for [MarkKind.bestMove], so that it needs no engine.
const exampleBestMove = NormalMove(from: Square.e5, to: Square.f3);
