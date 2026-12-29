import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/usage.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late Database database;
  setUp(() {
    database = openTemporaryDatabase();
    addTearDown(database.close);
  });

  void addGame({String? event, String? analysis, int addedAt = 9}) => database.execute(
    'INSERT INTO games (id, pgn, result, moves, event, analysis, added_at, changed_at) '
    "VALUES (hex(randomblob(4)), '1. e4 *', '*', 1, ?, ?, ?, 1)",
    [event, analysis, addedAt],
  );

  test('knows of nothing before anything was kept', () {
    expect(readUsage(database), (
      hasGames: false,
      hasAnalysis: false,
      hasPractised: false,
      since: null,
    ));
  });

  test('does not count games against the computer', () {
    addGame(event: 'RookLab');
    expect(readUsage(database).hasGames, isFalse);
    addGame();
    expect(readUsage(database).hasGames, isTrue);
  });

  test('knows of a player whose games are not here yet', () {
    database.execute(
      "INSERT INTO players (site, name, is_user, seen_at) VALUES ('lichess', 'A', 0, 1)",
    );
    expect(readUsage(database), (
      hasGames: true,
      hasAnalysis: false,
      hasPractised: false,
      since: null,
    ));
  });

  test('knows how far somebody has come, and since when', () {
    addGame(analysis: '{}');
    void attempt(String kind, int doneAt) => database.execute(
      'INSERT INTO attempts (id, kind, item, is_solved, done_at) VALUES (?, ?, 1, 1, ?)',
      [kind, kind, doneAt],
    );
    attempt('puzzle', 7);
    expect(readUsage(database), (
      hasGames: true,
      hasAnalysis: true,
      hasPractised: false,
      since: DateTime.fromMillisecondsSinceEpoch(7),
    ));
    attempt('mistake', 8);
    database
      ..execute("INSERT INTO runs VALUES ('s', 'storm', 9, 1500, 20, 1, 12, 1, 6, 9, NULL)")
      ..execute(
        "INSERT INTO books (id, title, length, added_at, changed_at) VALUES ('b', 'B', 1, 5, 9)",
      );
    final usage = readUsage(database);
    expect(usage.hasPractised, isTrue);
    expect(usage.since, DateTime.fromMillisecondsSinceEpoch(5));
  });
}
