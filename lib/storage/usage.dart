import 'package:sqlite3/sqlite3.dart';

/// How far somebody has come with the app, as far as the database knows it.
typedef Usage = ({
  /// Whether there are games from a site or a file, or a player to get them from. Those against the
  /// computer do not count.
  bool hasGames,
  bool hasAnalysis,

  /// Whether they have tried one of their mistakes again.
  bool hasPractised,

  /// Null if nothing was ever kept.
  DateTime? since,
});

Usage readUsage(Database database) {
  final row = database.select('''
    SELECT
      EXISTS (SELECT 1 FROM players)
        OR EXISTS (SELECT 1 FROM games WHERE event IS NOT 'RookLab') AS has_games,
      EXISTS (SELECT 1 FROM games WHERE analysis IS NOT NULL) AS has_analysis,
      EXISTS (SELECT 1 FROM attempts WHERE kind = 'mistake') AS has_practised,
      (SELECT min(at) FROM (
        SELECT min(added_at) AS at FROM games
        UNION ALL SELECT min(added_at) FROM books
        UNION ALL SELECT min(done_at) FROM attempts
        UNION ALL SELECT min(started_at) FROM runs)) AS since
  ''').single;
  final since = row['since'] as int?;
  return (
    hasGames: row['has_games'] == 1,
    hasAnalysis: row['has_analysis'] == 1,
    hasPractised: row['has_practised'] == 1,
    since: since == null ? null : DateTime.fromMillisecondsSinceEpoch(since),
  );
}
