import 'package:rooklab/chess/game.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/own_puzzles/own_puzzle.dart';
import 'package:rooklab/sheets/sheet.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/training/exercise.dart';

extension ExerciseOnPaper on Exercise {
  /// This as an exercise on a sheet. In puzzles from Lichess the other side moves first. On paper, the position after that
  /// move is the first one.
  SheetEntry onPaper({Map<String, String> tags = const {}}) {
    final isAnswer = game.start.position.turn != side;
    final start = isAnswer ? game.start.position.play(line.first) : game.start.position;
    final solved = line
        .skip(isAnswer ? 1 : 0)
        .fold(Game.from(GameNode(position: start), tags: tags), (game, move) => game.play(move));
    return (game: solved.toStart(), title: null);
  }
}

extension OwnPuzzlesOnPaper on Iterable<OwnPuzzle> {
  /// These as exercises on a sheet, with who played the games in the [library] that they are from.
  List<SheetEntry> onPaper(GameLibrary library) => [
    for (final puzzle in this)
      if (library.row(puzzle.origin.gameId) case final row)
        puzzle.start().onPaper(tags: row == null ? const {} : row._tags),
  ];
}

extension on GameRow {
  Map<String, String> get _tags => {
    'White': ?white,
    'Black': ?black,
    'Event': ?event,
    'Date': ?date,
  };
}
