import 'package:rooklab/storage/day_here.dart';
import 'package:sqlite3/sqlite3.dart';

/// What a list of games shows about one of them.
typedef GameRow = ({
  String id,
  String? white,
  String? black,
  String? event,

  /// The day on which it was played, as in PGN. On this device, if the time is known too.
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

  /// The address of the game on the site where it was played.
  String? link,

  /// As in PGN.
  String? timeControl,
});

/// The parts of a game that can be long.
typedef GameTexts = ({String pgn, String? analysis});

/// The games in the database.
class GameTable {
  GameTable(this._database);

  final Database _database;

  static const _columns =
      'id, white, black, event, date, result, moves, side, analysis IS NOT NULL AS is_analysed, '
      'white_accuracy, black_accuracy, link, time_control, '
      "CASE WHEN instr($_start, '[UTCDate \"') AND instr($_start, '[UTCTime \"') "
      "THEN substr($_start, instr($_start, '[UTCDate \"') + 10, 10) || ' ' || "
      "substr($_start, instr($_start, '[UTCTime \"') + 10, 8) END AS moment";

  /// What a game says about itself comes first in its text.
  static const _start = 'substr(pgn, 1, 1000)';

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

  String? findLink(String link) =>
      _database.select('SELECT id FROM games WHERE link = ?', [link]).firstOrNull?['id'] as String?;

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
      'white_accuracy, black_accuracy, link, time_control, added_at, changed_at) '
      'VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)',
      [
        ...[game.id, texts.pgn, game.white, game.black, game.event, game.date, game.result],
        ...[game.moves, game.side, texts.analysis, game.whiteAccuracy, game.blackAccuracy],
        ...[game.link, game.timeControl, time, time],
      ],
    );
  }

  void setSide(String id, String? side) => _database.execute(
    'UPDATE games SET side = ?, mistakes_taken = 0, facts = NULL, changed_at = ? WHERE id = ?',
    [side, _now, id],
  );

  /// Sets the side in all games of [name] with a link that starts with [linkStart] or without any, except
  /// where the user has said it already.
  void setUser(String name, {required String linkStart}) => _database.execute(
    "UPDATE games SET side = iif(white = ?1 COLLATE NOCASE, 'white', 'black'), mistakes_taken = 0, "
    'facts = NULL, '
    'changed_at = ?3 '
    'WHERE side IS NULL AND (link IS NULL OR substr(link, 1, length(?2)) = ?2) '
    'AND (white = ?1 COLLATE NOCASE OR black = ?1 COLLATE NOCASE)',
    [name, linkStart, _now],
  );

  /// Takes back what [setUser] has said with the same arguments. It does not know whether the user has said it for
  /// one of these games themselves, but both said the same.
  void clearUser(String name, {required String linkStart}) => _database.execute(
    'UPDATE games SET side = NULL, mistakes_taken = 0, facts = NULL, changed_at = ?3 '
    'WHERE (link IS NULL OR substr(link, 1, length(?2)) = ?2) '
    "AND (side = 'white' AND white = ?1 COLLATE NOCASE "
    "OR side = 'black' AND black = ?1 COLLATE NOCASE)",
    [name, linkStart, _now],
  );

  void setAnalysis(
    String id,
    String analysis, {
    required double? whiteAccuracy,
    required double? blackAccuracy,
  }) => _database
    ..execute(
      'UPDATE games SET mistakes_taken = 0, facts = NULL, analysis = ?, white_accuracy = ?, '
      'black_accuracy = ?, changed_at = ? '
      'WHERE id = ?',
      [analysis, whiteAccuracy, blackAccuracy, _now, id],
    )
    // There may be other puzzles in it now.
    ..execute('DELETE FROM own_puzzle_searches WHERE game_id = ?', [id]);

  /// What is known about the games in the form in which it was written, by their identifiers.
  Map<String, String> readFacts() => {
    for (final row in _database.select('SELECT id, facts FROM games WHERE facts IS NOT NULL'))
      row['id'] as String: row['facts'] as String,
  };

  /// This is no change of the game.
  void setFacts(String id, String facts) =>
      _database.execute('UPDATE games SET facts = ? WHERE id = ?', [facts, id]);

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
    date: switch (row['moment']) {
      final String moment when !moment.contains('?') => dayHere(moment),
      _ => row['date'] as String?,
    },
    result: row['result'] as String,
    moves: row['moves'] as int,
    side: row['side'] as String?,
    isAnalysed: row['is_analysed'] == 1,
    whiteAccuracy: row['white_accuracy'] as double?,
    blackAccuracy: row['black_accuracy'] as double?,
    link: row['link'] as String?,
    timeControl: row['time_control'] as String?,
  );
}
