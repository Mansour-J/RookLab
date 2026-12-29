import 'package:sqlite3/sqlite3.dart';

/// How a game ended for the user. The names are stored. Never change them.
enum BotGameOutcome { won, drawn, lost }

/// How many games against somebody ended in each way.
typedef BotRecord = ({int won, int drawn, int lost});

/// The games against bots that count, in the database. There is a row for each, because numbers would count a
/// game twice when a backup is restored that has it too.
class BotGameTable {
  BotGameTable(this._database);

  final Database _database;

  void add(
    String id, {
    required String bot,
    required BotGameOutcome outcome,
    required DateTime playedAt,
  }) => _database.execute(
    'INSERT INTO bot_games (id, bot, outcome, played_at) VALUES (?, ?, ?, ?)',
    [id, bot, outcome.name, playedAt.millisecondsSinceEpoch],
  );

  /// The records by the names of the bots. The one that the user played last comes first.
  Map<String, BotRecord> readAll() => {
    for (final row in _database.select(
      "SELECT bot, sum(outcome = 'won') AS won, sum(outcome = 'drawn') AS drawn, "
      "sum(outcome = 'lost') AS lost FROM bot_games GROUP BY bot ORDER BY max(played_at) DESC, bot",
    ))
      row['bot'] as String: (
        won: row['won'] as int,
        drawn: row['drawn'] as int,
        lost: row['lost'] as int,
      ),
  };

  void deleteAll() => _database.execute('DELETE FROM bot_games');
}
