import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:sqlite3/sqlite3.dart';

/// What the user has decided about a puzzle. The names are stored. Never change them.
enum PuzzleStatus {
  /// Nothing yet. Every puzzle starts like this.
  ready,

  /// The user wants to train it.
  published,

  /// The user never wants to see it again.
  blocked,
}

/// A puzzle that was made from the games of a player.
typedef OwnPuzzleRow = ({
  /// Follows from the player, the position and the first move, so that the same puzzle from another game,
  /// or from another device, is the same one.
  String id,

  /// The name of the site, or empty for games from elsewhere.
  String site,
  String player,

  /// The position in which the user has to move.
  String fen,

  /// The moves of both sides as in UCI, separated by spaces.
  String line,

  /// For each of the user's moves, others that are as good: `-` or some separated by commas.
  String alternatives,

  /// The names of the themes, separated by spaces.
  String themes,

  /// From 1 to 3.
  int difficulty,

  /// How much it is worth to train this, from 0 to 100.
  double quality,

  /// Whether nothing else wins, at any of the user's moves.
  bool isOnlyMove,
});

/// The place in a game where a puzzle is from.
typedef PuzzleOrigin = ({
  String gameId,

  /// `white` or `black`.
  String side,

  /// How many moves had been played.
  int ply,

  /// What the player did instead, as in UCI.
  String played,
});

/// A puzzle with everything that the lists show.
typedef StoredOwnPuzzle = ({OwnPuzzleRow puzzle, PuzzleOrigin origin, PuzzleStatus status});

/// The puzzles from the games of the user and of other players, in the database.
class OwnPuzzleTable {
  OwnPuzzleTable(this._database);

  final Database _database;

  /// The best first. A puzzle without a game is left out: when the game comes back, so does the puzzle.
  List<StoredOwnPuzzle> readAll() => [
    for (final row in _database.select(
      'SELECT own_puzzles.*, game_id, side, ply, played, min(own_puzzle_games.rowid) '
      'FROM own_puzzles JOIN own_puzzle_games ON puzzle_id = own_puzzles.id '
      'WHERE game_id IN (SELECT id FROM games) '
      'GROUP BY own_puzzles.id ORDER BY quality DESC, own_puzzles.id',
    ))
      (
        puzzle: (
          id: row['id'] as String,
          site: row['site'] as String,
          player: row['player'] as String,
          fen: row['fen'] as String,
          line: row['line'] as String,
          alternatives: row['alternatives'] as String,
          themes: row['themes'] as String,
          difficulty: row['difficulty'] as int,
          quality: row['quality'] as double,
          isOnlyMove: row['is_only_move'] == 1,
        ),
        origin: (
          gameId: row['game_id'] as String,
          side: row['side'] as String,
          ply: row['ply'] as int,
          played: row['played'] as String,
        ),
        status: PuzzleStatus.values.asNameMap()[row['status']] ?? PuzzleStatus.ready,
      ),
  ];

  /// The games that have been searched for puzzles since they were last analysed, and for which side.
  Set<(String, String)> readSearched() => {
    for (final row in _database.select('SELECT game_id, side FROM own_puzzle_searches'))
      (row['game_id'] as String, row['side'] as String),
  };

  /// Remembers what was [found] in a game for one side, instead of what was there before.
  ///
  /// What the user has decided about a puzzle, or done with it, is worth more than whether the engine
  /// finds it once more. Only puzzles without any of that disappear.
  void setFound(
    String gameId,
    String side,
    Iterable<({OwnPuzzleRow puzzle, int ply, String played})> found, {
    required DateTime now,
  }) => _database.inTransaction(() {
    _database.execute(
      'DELETE FROM own_puzzle_games WHERE game_id = ? AND side = ? AND puzzle_id IN '
      "(SELECT id FROM own_puzzles WHERE status = 'ready' "
      'AND id NOT IN (SELECT item FROM attempts WHERE kind = ?))',
      [gameId, side, TrainingKind.ownPuzzle.name],
    );
    for (final (:puzzle, :ply, :played) in found) {
      _database
        ..execute(
          'INSERT INTO own_puzzles (id, site, player, fen, line, alternatives, themes, difficulty, '
          "quality, is_only_move, status, added_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'ready', ?) "
          'ON CONFLICT (id) DO UPDATE SET line = excluded.line, alternatives = excluded.alternatives, '
          'themes = excluded.themes, difficulty = excluded.difficulty, quality = excluded.quality, '
          'is_only_move = excluded.is_only_move',
          [
            ...[
              puzzle.id,
              puzzle.site,
              puzzle.player,
              puzzle.fen,
              puzzle.line,
              puzzle.alternatives,
            ],
            ...[puzzle.themes, puzzle.difficulty, puzzle.quality, if (puzzle.isOnlyMove) 1 else 0],
            now.millisecondsSinceEpoch,
          ],
        )
        ..execute(
          'INSERT OR REPLACE INTO own_puzzle_games (puzzle_id, game_id, side, ply, played) '
          'VALUES (?, ?, ?, ?, ?)',
          [puzzle.id, gameId, side, ply, played],
        );
    }
    _database.execute('INSERT OR IGNORE INTO own_puzzle_searches (game_id, side) VALUES (?, ?)', [
      gameId,
      side,
    ]);
    _deleteUnused();
  });

  void setStatus(String id, PuzzleStatus status, {required DateTime now}) => _database.execute(
    'UPDATE own_puzzles SET status = ?, decided_at = ? WHERE id = ?',
    [status.name, now.millisecondsSinceEpoch, id],
  );

  /// Deletes what is left of games that were deleted. Not at once, because the user can undo that.
  void deleteOrphans() => _database.inTransaction(() {
    _database
      ..execute('DELETE FROM own_puzzle_games WHERE game_id NOT IN (SELECT id FROM games)')
      ..execute('DELETE FROM own_puzzle_searches WHERE game_id NOT IN (SELECT id FROM games)');
    _deleteUnused();
  });

  void _deleteUnused() => _database.execute(
    'DELETE FROM own_puzzles WHERE id NOT IN (SELECT puzzle_id FROM own_puzzle_games)',
  );
}
