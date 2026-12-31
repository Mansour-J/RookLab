import 'package:material_ui/material_ui.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/puzzles.dart';

/// Themes that somebody would look for in the same place.
enum ThemeGroup {
  mates([PuzzleTheme.mateIn1, PuzzleTheme.mateIn2, PuzzleTheme.mateIn3, PuzzleTheme.backRankMate]),
  tactics([
    PuzzleTheme.fork,
    PuzzleTheme.pin,
    PuzzleTheme.skewer,
    PuzzleTheme.discoveredAttack,
    PuzzleTheme.doubleCheck,
    PuzzleTheme.deflection,
    PuzzleTheme.attraction,
    PuzzleTheme.hangingPiece,
    PuzzleTheme.trappedPiece,
  ]),
  moves([
    PuzzleTheme.sacrifice,
    PuzzleTheme.defensiveMove,
    PuzzleTheme.quietMove,
    PuzzleTheme.promotion,
  ]),
  endgames([PuzzleTheme.endgame, PuzzleTheme.rookEndgame, PuzzleTheme.pawnEndgame]),
  earlier([PuzzleTheme.opening, PuzzleTheme.middlegame]);

  const ThemeGroup(this.themes);

  final List<PuzzleTheme> themes;

  String label(AppLocalizations l10n) => switch (this) {
    mates => l10n.themesMates,
    tactics => l10n.themesTactics,
    moves => l10n.themesMoves,
    endgames => l10n.themesEndgames,
    earlier => l10n.themesEarlier,
  };
}

/// All themes in their groups, so that one is found without reading all of them.
class ThemeChips extends StatelessWidget {
  const ThemeChips({super.key, required this.chipOf});

  final Widget Function(PuzzleTheme theme) chipOf;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final group in ThemeGroup.values) ...[
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Semantics(
              header: true,
              child: Text(group.label(l10n), style: Theme.of(context).textTheme.titleSmall),
            ),
          ),
          Wrap(spacing: 8, children: [for (final theme in group.themes) chipOf(theme)]),
        ],
      ],
    );
  }
}
