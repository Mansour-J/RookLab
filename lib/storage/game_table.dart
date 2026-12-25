import 'package:sqlite3/sqlite3.dart';

/// What a list of games shows about one of them.
typedef GameRow = ({
  String id,
  String? white,
  String? black,
  String? event,
  String? date,

  /// As in PGN.
  String result,
  int moves,

  /// The side that the user played, `white` or `black`.
  String? side,
  bool isAnalysed,

  /// From 0 to 100.
  double? whiteAccuracy,
  double? blackAccuracy,
});

/// The parts of a game that can be long.
typedef GameTexts = ({String pgn, String? analysis});

/// The games in the database.
class GameTable {
  GameTable(this._database);

  final Database _database;

  static const _columns =
      'id, white, black, event, date, result, moves, side, analysis IS NOT NULL AS is_analysed, '
      'white_accuracy, black_accuracy';

  /// The games that were added last come first, and those that were added together in their own order.
  List<GameRow> readAll() => [
    for (final row in _database.select(
      'SELECT $_columns FROM games ORDER BY added_at DESC, rowid ASC',
    ))
      _read(row),
  ];

  GameTexts? readTexts(String id) =>
      switch (_database.select('SELECT pgn, analysis FROM games WHERE id = ?', [id])) {
        [final row] => (pgn: row['pgn'] as String, analysis: row['analysis'] as String?),
        _ => null,
      };

  /// The game with exactly this text, if there is one.
  String? find({required String pgn, required String? white, required String? black}) =>
      _database.select('SELECT id FROM games WHERE white IS ? AND black IS ? AND pgn = ?', [
            white,
            black,
            pgn,
          ]).firstOrNull?['id']
          as String?;

  /// The side that the user played the last time that one of the players was called [name], and the user
  /// said which side was theirs.
  bool isUser(String name) => _database.select(
    "SELECT 1 FROM games WHERE (white = ?1 AND side = 'white') OR (black = ?1 AND side = 'black') "
    'LIMIT 1',
    [name],
  ).isNotEmpty;

  void insert(GameRow game, GameTexts texts, {required DateTime addedAt}) {
    final time = addedAt.millisecondsSinceEpoch;
    _database.execute(
      'INSERT INTO games (id, pgn, white, black, event, date, result, moves, side, analysis, '
      'white_accuracy, black_accuracy, added_at, changed_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        ...[game.id, texts.pgn, game.white, game.black, game.event, game.date, game.result],
        ...[game.moves, game.side, texts.analysis, game.whiteAccuracy, game.blackAccuracy],
        ...[time, time],
      ],
    );
  }

  void setSide(String id, String? side) => _database.execute(
    'UPDATE games SET side = ?, mistakes_taken = 0, changed_at = ? WHERE id = ?',
    [side, _now, id],
  );

  void setAnalysis(
    String id,
    String analysis, {
    required double? whiteAccuracy,
    required double? blackAccuracy,
  }) => _database.execute(
    'UPDATE games SET mistakes_taken = 0, analysis = ?, white_accuracy = ?, black_accuracy = ?, changed_at = ? '
    'WHERE id = ?',
    [analysis, whiteAccuracy, blackAccuracy, _now, id],
  );

  void delete(String id) => _database.execute('DELETE FROM games WHERE id = ?', [id]);

  DateTime? addedAt(String id) =>
      switch (_database.select('SELECT added_at FROM games WHERE id = ?', [id])) {
        [final row] => DateTime.fromMillisecondsSinceEpoch(row['added_at'] as int),
        _ => null,
      };

  static int get _now => DateTime.now().millisecondsSinceEpoch;

  static GameRow _read(Row row) => (
    id: row['id'] as String,
    white: row['white'] as String?,
    black: row['black'] as String?,
    event: row['event'] as String?,
    date: row['date'] as String?,
    result: row['result'] as String,
    moves: row['moves'] as int,
    side: row['side'] as String?,
    isAnalysed: row['is_analysed'] == 1,
    whiteAccuracy: row['white_accuracy'] as double?,
    blackAccuracy: row['black_accuracy'] as double?,
  );
}
