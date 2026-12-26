import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/puzzles.dart';

/// How hard a puzzle is. Nobody else has solved it, so there is no rating.
enum PuzzleDifficulty { easy, medium, hard }

/// A chance that was missed in a game, as the generator finds it.
typedef MissedPuzzle = ({
  /// How many moves had been played in the game.
  int ply,
  Position start,

  /// The moves of both sides.
  List<Move> line,

  /// For each of the moves that have to be found, others that also win.
  List<List<Move>> alternatives,
  bool isOnlyMove,
  Set<PuzzleTheme> themes,
  PuzzleDifficulty difficulty,

  /// From 0 to 100.
  double quality,
  Move played,
});

/// A puzzle from a game that is in the library.
final class OwnPuzzle {
  OwnPuzzle(this._stored);

  final StoredOwnPuzzle _stored;

  String get id => _stored.puzzle.id;
  String get fen => _stored.puzzle.fen;
  PuzzleStatus get status => _stored.status;
  PuzzleOrigin get origin => _stored.origin;
  double get quality => _stored.puzzle.quality;
  bool get isOnlyMove => _stored.puzzle.isOnlyMove;

  /// The side that has to find the moves.
  Side get side => Side.values.byName(origin.side);

  PuzzleDifficulty get difficulty => PuzzleDifficulty.values[_stored.puzzle.difficulty - 1];

  late final Set<PuzzleTheme> themes = {
    for (final name in _stored.puzzle.themes.split(' ')) ?PuzzleTheme.values.asNameMap()[name],
  };

  /// The player whose puzzle it is, if that is one of the [players]. Otherwise the user played it
  /// somewhere else.
  GameGroup groupIn(List<GamesOfPlayer> players) =>
      players
          .where(
            (it) =>
                it.site.name == _stored.puzzle.site &&
                it.name.toLowerCase() == _stored.puzzle.player.toLowerCase(),
          )
          .firstOrNull ??
      const OtherGames();

  /// Throws if what is stored makes no sense.
  Exercise start() => Exercise(
    Chess.fromSetup(Setup.parseFen(fen)),
    line: _moves(_stored.puzzle.line, ' '),
    side: side,
    acceptsAnyMate: true,
    alternatives: {
      for (final (index, moves) in _stored.puzzle.alternatives.split(' ').indexed)
        if (moves != '-') 2 * index: _moves(moves, ',').toSet(),
    },
  );

  /// What was played in the game, on a board of its own.
  late final MoveNode played = _firstMove(origin.played);

  /// What should have been played.
  late final MoveNode best = _firstMove(_stored.puzzle.line.split(' ').first);

  MoveNode _firstMove(String uci) =>
      Game(Chess.fromSetup(Setup.parseFen(fen))).play(Move.parse(uci)!).moves.single;

  static List<Move> _moves(String text, String separator) => [
    for (final uci in text.split(separator)) Move.parse(uci)!,
  ];
}

/// How [puzzle] is stored that was found for [side] in the game of [row].
({OwnPuzzleRow puzzle, int ply, String played}) storedPuzzle(
  MissedPuzzle puzzle,
  GameRow row,
  Side side,
) {
  final site = GameSite.ofLink(row.link)?.name ?? '';
  final player = (side == Side.white ? row.white : row.black) ?? '';
  final fen = puzzle.start.fen;
  final position = fen.split(' ').take(4).join(' ');
  return (
    puzzle: (
      id: '$site/${player.toLowerCase()}/$position ${puzzle.line.first.uci}',
      site: site,
      player: player,
      fen: fen,
      line: puzzle.line.map((move) => move.uci).join(' '),
      alternatives: [
        for (final moves in puzzle.alternatives)
          moves.isEmpty ? '-' : moves.map((move) => move.uci).join(','),
      ].join(' '),
      themes: puzzle.themes.map((theme) => theme.name).join(' '),
      difficulty: puzzle.difficulty.index + 1,
      quality: puzzle.quality,
      isOnlyMove: puzzle.isOnlyMove,
    ),
    ply: puzzle.ply,
    played: puzzle.played.uci,
  );
}
