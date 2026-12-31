import 'package:rooklab/exercises/practice_view.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';

/// A mistake as something to practise.
PracticeMoment momentOf(Mistake mistake, AppLocalizations l10n) => (
  move: mistake.move,
  limit: mistake.report.limit,
  gameId: mistake.review.gameId!,
  title: mistake.source.game.tags.players ?? l10n.game,
  ply: int.parse(mistake.review.item) + 1,
  user: mistake.source.row.userSide,
);

extension PuzzleThemeWords on PuzzleTheme {
  String label(AppLocalizations l10n) => switch (this) {
    PuzzleTheme.mateIn1 => l10n.themeMateIn1,
    PuzzleTheme.mateIn2 => l10n.themeMateIn2,
    PuzzleTheme.mateIn3 => l10n.themeMateIn3,
    PuzzleTheme.backRankMate => l10n.themeBackRankMate,
    PuzzleTheme.fork => l10n.themeFork,
    PuzzleTheme.pin => l10n.themePin,
    PuzzleTheme.skewer => l10n.themeSkewer,
    PuzzleTheme.discoveredAttack => l10n.themeDiscoveredAttack,
    PuzzleTheme.doubleCheck => l10n.themeDoubleCheck,
    PuzzleTheme.deflection => l10n.themeDeflection,
    PuzzleTheme.attraction => l10n.themeAttraction,
    PuzzleTheme.hangingPiece => l10n.themeHangingPiece,
    PuzzleTheme.trappedPiece => l10n.themeTrappedPiece,
    PuzzleTheme.sacrifice => l10n.themeSacrifice,
    PuzzleTheme.defensiveMove => l10n.themeDefensiveMove,
    PuzzleTheme.quietMove => l10n.themeQuietMove,
    PuzzleTheme.promotion => l10n.themePromotion,
    PuzzleTheme.opening => l10n.themeOpening,
    PuzzleTheme.middlegame => l10n.themeMiddlegame,
    PuzzleTheme.endgame => l10n.themeEndgame,
    PuzzleTheme.rookEndgame => l10n.themeRookEndgame,
    PuzzleTheme.pawnEndgame => l10n.themePawnEndgame,
  };
}

extension PuzzleThemesWords on Set<PuzzleTheme> {
  /// What puzzles are about, with no more than the first [most] themes.
  String inWords(AppLocalizations l10n, {int most = 2}) {
    final names = [
      for (final theme in PuzzleTheme.values)
        if (contains(theme)) theme.label(l10n),
    ];
    if (names.isEmpty) return l10n.mixedThemes;
    return names.length <= most
        ? names.join(', ')
        : l10n.themesAndMore(names.take(most).join(', '), names.length - most);
  }
}

extension TrapWords on Trap {
  /// Why it works.
  String idea(AppLocalizations l10n) => switch (this) {
    Trap.legal => l10n.trapLegal,
    Trap.friedLiver => l10n.trapFriedLiver,
    Trap.petrov => l10n.trapPetrov,
    Trap.damiano => l10n.trapDamiano,
    Trap.philidor => l10n.trapPhilidor,
    Trap.caroKann => l10n.trapCaroKann,
    Trap.magnusSmith => l10n.trapMagnusSmith,
    Trap.frenchAdvance => l10n.trapFrenchAdvance,
    Trap.greco => l10n.trapGreco,
    Trap.dutch => l10n.trapDutch,
    Trap.acceptedGambit => l10n.trapAcceptedGambit,
    Trap.blackburne => l10n.trapBlackburne,
    Trap.noahsArk => l10n.trapNoahsArk,
    Trap.mortimer => l10n.trapMortimer,
    Trap.fishingPole => l10n.trapFishingPole,
    Trap.stafford => l10n.trapStafford,
    Trap.kingsGambit => l10n.trapKingsGambit,
    Trap.siberian => l10n.trapSiberian,
    Trap.lasker => l10n.trapLasker,
    Trap.elephant => l10n.trapElephant,
    Trap.kieninger => l10n.trapKieninger,
    Trap.englund => l10n.trapEnglund,
  };

  /// Which opening it belongs to, and the idea, for a line in a list.
  String summary(AppLocalizations l10n) => [?opening, shortIdea(l10n)].join(' · ');

  String shortIdea(AppLocalizations l10n) => switch (this) {
    Trap.legal => l10n.shortTrapLegal,
    Trap.friedLiver => l10n.shortTrapFriedLiver,
    Trap.petrov => l10n.shortTrapPetrov,
    Trap.damiano => l10n.shortTrapDamiano,
    Trap.philidor => l10n.shortTrapPhilidor,
    Trap.caroKann => l10n.shortTrapCaroKann,
    Trap.magnusSmith => l10n.shortTrapMagnusSmith,
    Trap.frenchAdvance => l10n.shortTrapFrenchAdvance,
    Trap.greco => l10n.shortTrapGreco,
    Trap.dutch => l10n.shortTrapDutch,
    Trap.acceptedGambit => l10n.shortTrapAcceptedGambit,
    Trap.blackburne => l10n.shortTrapBlackburne,
    Trap.noahsArk => l10n.shortTrapNoahsArk,
    Trap.mortimer => l10n.shortTrapMortimer,
    Trap.fishingPole => l10n.shortTrapFishingPole,
    Trap.stafford => l10n.shortTrapStafford,
    Trap.kingsGambit => l10n.shortTrapKingsGambit,
    Trap.siberian => l10n.shortTrapSiberian,
    Trap.lasker => l10n.shortTrapLasker,
    Trap.elephant => l10n.shortTrapElephant,
    Trap.kieninger => l10n.shortTrapKieninger,
    Trap.englund => l10n.shortTrapEnglund,
  };
}
