import 'package:dartchess/dartchess.dart' show Side;
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/notation/date_words.dart';
import 'package:rooklab/own_puzzles/own_puzzle.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';

/// The page with the players whose games there are puzzles from.
const ownPuzzlesLocation = '/training/own';

/// What is shown of somebody's puzzles.
enum PuzzleLane {
  /// All that there are to train: whatever the user has not left out.
  training,
  leftOut;

  bool holds(OwnPuzzle puzzle) => (puzzle.status == PuzzleStatus.blocked) == (this == leftOut);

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

extension PuzzlesToTrain on Iterable<OwnPuzzle> {
  List<OwnPuzzle> inLane(PuzzleLane lane) => [
    for (final puzzle in this)
      if (lane.holds(puzzle)) puzzle,
  ];

  /// Those to train: first the ones that are new, then those that went wrong, and at the end what was solved. The best
  /// come first in each part. The [results] say how it went the last time.
  List<OwnPuzzle> toTrain(Map<String, bool> results) {
    final puzzles = inLane(PuzzleLane.training);
    return [
      for (final result in [null, false, true])
        for (final puzzle in puzzles)
          if (results[puzzle.id] == result) puzzle,
    ];
  }

  /// How many were not solved the last time, or never tried.
  int unsolved(Map<String, bool> results) =>
      inLane(PuzzleLane.training).where((puzzle) => !(results[puzzle.id] ?? false)).length;

  String statusInWords(AppLocalizations l10n, Map<String, bool> results) =>
      l10n.ownPuzzlesStatus(inLane(PuzzleLane.training).length, unsolved(results));
}

extension GameOfPuzzle on OwnPuzzle {
  /// Which of the games in the [library] it is from.
  String gameIn(List<GameRow> library, AppLocalizations l10n, {required DateTime now}) {
    final row = library.where((row) => row.id == origin.gameId).firstOrNull;
    if (row == null) return l10n.game;
    final opponent = side == Side.white ? row.black : row.white;
    return [
      if (opponent != null) l10n.againstOpponent(opponent),
      ?dateInWords(l10n, row.date, now: now),
    ].join(' · ');
  }
}
