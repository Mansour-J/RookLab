import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/first_use.dart';

void main() {
  test('knows when something was kept for the first time, whatever it was', () {
    final database = openTemporaryDatabase();
    addTearDown(database.close);
    expect(readFirstUse(database), isNull);
    for (final (at, sql) in [
      (
        9,
        "INSERT INTO games (id, pgn, result, moves, added_at, changed_at) VALUES ('g', '*', '*', 0, 9, 1)",
      ),
      (8, "INSERT INTO runs VALUES ('s', 'storm', 9, 1500, 20, 1, 12, 1, 8, 9, NULL)"),
      (
        7,
        "INSERT INTO attempts (id, kind, item, is_solved, done_at) VALUES ('a', 'puzzle', 1, 1, 7)",
      ),
      (6, "INSERT INTO books (id, title, length, added_at, changed_at) VALUES ('b', 'B', 1, 6, 9)"),
    ]) {
      database.execute(sql);
      expect(readFirstUse(database), DateTime.fromMillisecondsSinceEpoch(at));
    }
  });
}
