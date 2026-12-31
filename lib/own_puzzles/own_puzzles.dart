import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/own_puzzles/own_puzzle.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';
import 'package:rooklab/training/training.dart';

/// All puzzles from the games in the library, the best first.
final ownPuzzlesProvider = NotifierProvider<OwnPuzzles, List<OwnPuzzle>>(OwnPuzzles.new);

class OwnPuzzles extends Notifier<List<OwnPuzzle>> {
  OwnPuzzleTable get _table => OwnPuzzleTable(ref.read(databaseProvider));

  @override
  List<OwnPuzzle> build() {
    ref
      ..watch(gameLibraryProvider)
      ..watch(restoredProvider);
    return _read();
  }

  List<OwnPuzzle> _read() => _table.readAll().map(OwnPuzzle.new).toList();

  /// Reads everything again, after puzzles were found.
  void refresh() => state = _read();

  void decide(OwnPuzzle puzzle, PuzzleStatus status) {
    _table.setStatus(puzzle.id, status, now: ref.read(clockProvider)());
    refresh();
  }
}

/// Someone whose games there can be puzzles from. [OtherGames] stands for the user, in games that are of
/// none of the players that are known.
typedef PuzzlePlayer = ({GameGroup group, int games, List<OwnPuzzle> puzzles});

extension OfStatus on Iterable<OwnPuzzle> {
  List<OwnPuzzle> having(PuzzleStatus status) => where((it) => it.status == status).toList();

  /// How many were not solved the last time, or never tried. The [results] say how that went. Those that the user has
  /// left out do not count.
  int unsolved(Map<String, bool> results) =>
      where((puzzle) => puzzle.status != PuzzleStatus.blocked && !(results[puzzle.id] ?? false))
          .length;
}

/// The sides of a game whose missed chances are of interest, and whose they are.
List<({GameGroup group, Side side})> sidesIn(GameRow row, List<GamesOfPlayer> players) {
  final known = [
    for (final player in players)
      if (player.sideIn(row) case final side?) (group: player, side: side),
  ];
  final user = row.userSide;
  return [
    ...known,
    if (user != null && known.every((it) => it.side != user))
      (group: const OtherGames(), side: user),
  ];
}

/// Everyone who has an analysed game, in the order of the Games page.
final puzzlePlayersProvider = Provider.autoDispose<List<PuzzlePlayer>>((ref) {
  final players = ref.watch(knownPlayersProvider);
  final games = <GameGroup, int>{};
  for (final row in ref.watch(gameLibraryProvider)) {
    if (!row.isAnalysed) continue;
    for (final (:group, side: _) in sidesIn(row, players)) {
      games[group] = (games[group] ?? 0) + 1;
    }
  }
  final puzzles = <GameGroup, List<OwnPuzzle>>{};
  for (final puzzle in ref.watch(ownPuzzlesProvider)) {
    puzzles.putIfAbsent(puzzle.groupIn(players), () => []).add(puzzle);
  }
  return [
    for (final group in [...players, const OtherGames()])
      if (games[group] case final count?)
        (group: group, games: count, puzzles: puzzles[group] ?? const []),
  ];
});

/// How many puzzles from the games of the user are still to be solved, and not from those of others. Null if there are
/// none to train at all.
final openPuzzlesOfUserProvider = Provider.autoDispose<int?>((ref) {
  final accounts = ref.watch(accountsProvider(const UserGames()));
  final puzzles = [
    for (final (:group, games: _, :puzzles) in ref.watch(puzzlePlayersProvider))
      if (group is OtherGames || accounts.contains(group)) ...puzzles,
  ];
  return puzzles.every((it) => it.status == PuzzleStatus.blocked)
      ? null
      : puzzles.unsolved(ref.watch(trainingProvider.select((state) => state.ownPuzzles)));
});
