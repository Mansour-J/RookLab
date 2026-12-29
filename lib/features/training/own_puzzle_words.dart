import 'package:dartchess/dartchess.dart' show Side;
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/own_puzzles/own_puzzle.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';

/// The page with the players whose games there are puzzles from.
const ownPuzzlesLocation = '/training/own';

/// What is shown of somebody's puzzles.
enum PuzzleLane {
  review(PuzzleStatus.ready),
  published(PuzzleStatus.published),
  blocked(PuzzleStatus.blocked);

  const PuzzleLane(this.status);

  final PuzzleStatus status;

  static PuzzleLane? of(String? name) => values.asNameMap()[name];
}

extension PuzzleLocation on GameGroup {
  /// The page with the puzzles from the games of this group.
  String get puzzleLocation => switch (this) {
    GamesOfPlayer(:final site, :final name) =>
      '$ownPuzzlesLocation/players/${site.name}/${Uri.encodeComponent(name)}',
    // The puzzles belong to the accounts.
    OtherGames() || UserGames() || GamesOfPerson() => '$ownPuzzlesLocation/other',
  };

  String laneLocation(PuzzleLane lane) => '$puzzleLocation?show=${lane.name}';

  String locationOf(OwnPuzzle puzzle, PuzzleLane lane) =>
      '$puzzleLocation/puzzle?show=${lane.name}&id=${Uri.encodeQueryComponent(puzzle.id)}';

  String title(AppLocalizations l10n) => switch (this) {
    GamesOfPlayer(:final name) => name,
    OtherGames() || UserGames() || GamesOfPerson() => l10n.yourOtherGames,
  };
}

extension DifficultyWords on PuzzleDifficulty {
  String label(AppLocalizations l10n) => switch (this) {
    PuzzleDifficulty.easy => l10n.easyPuzzle,
    PuzzleDifficulty.medium => l10n.mediumPuzzle,
    PuzzleDifficulty.hard => l10n.hardPuzzle,
  };
}

extension PuzzlesInWords on Iterable<OwnPuzzle> {
  String statusInWords(AppLocalizations l10n) => l10n.ownPuzzlesStatus(
    having(PuzzleStatus.ready).length,
    having(PuzzleStatus.published).length,
  );
}

extension GameOfPuzzle on OwnPuzzle {
  /// Which of the games in the [library] it is from.
  String gameIn(List<GameRow> library, AppLocalizations l10n) {
    final row = library.where((row) => row.id == origin.gameId).firstOrNull;
    if (row == null) return l10n.game;
    final opponent = side == Side.white ? row.black : row.white;
    return [
      if (opponent != null) l10n.againstOpponent(opponent),
      ?{'Date': ?row.date}.occasion,
    ].join(' · ');
  }
}
