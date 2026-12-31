import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/puzzle_file.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/own_puzzles.dart';

void main() {
  late String path;
  setUp(() {
    final folder = Directory.systemTemp.createTempSync('rooklab-puzzles');
    addTearDown(() => folder.deleteSync(recursive: true));
    path = '${folder.path}/puzzles.db';
    writePuzzleFile(path, [
      for (var i = 0; i < 60; i++)
        (
          id: '$i',
          rating: 1000 + i ~/ 10,
          themes: {'fork', if (i.isEven) 'pin', if (i == 7) 'rare'},
        ),
    ]);
  });

  List<PuzzleRow> choose({
    int lowest = 0,
    int highest = 9999,
    int count = 100,
    int seed = 1,
    String? theme,
    Set<String> except = const {},
  }) => choosePuzzles((
    path: path,
    lowest: lowest,
    highest: highest,
    count: count,
    seed: seed,
    theme: theme,
    except: except,
  ));

  Set<int> ids(List<PuzzleRow> rows) {
    final ids = {for (final row in rows) int.parse(row.id)};
    expect(ids, hasLength(rows.length));
    return ids;
  }

  test('finds everything that fits, each once', () {
    expect(ids(choose()), {for (var i = 0; i < 60; i++) i});
    expect(ids(choose(lowest: 1002, highest: 1003)), {for (var i = 20; i < 40; i++) i});
    expect(ids(choose(theme: 'pin')), {for (var i = 0; i < 60; i += 2) i});
    expect(ids(choose(theme: 'pin', lowest: 1005)), {50, 52, 54, 56, 58});
    expect(ids(choose(lowest: 1005, except: {'50', '51'})), {for (var i = 52; i < 60; i++) i});
    final row = choose(theme: 'rare').single;
    expect(row.id, '7');
    expect(row.rating, 1000);
    expect(row.fen, startsWith('5rk1/'));
    expect(row.moves, 'g8f8 g6g7');
    expect(row.themes.toSet(), {'fork', 'rare'});
  });

  test('counts everything that fits', () {
    int count({int lowest = 0, int highest = 9999, String? theme}) => countPuzzles((
      path: path,
      lowest: lowest,
      highest: highest,
      count: 1,
      seed: 0,
      theme: theme,
      except: const {'1'},
    ));
    expect(count(), 60);
    expect(count(lowest: 1002, highest: 1003), 20);
    expect(count(theme: 'pin'), 30);
    expect(count(theme: 'pin', lowest: 1005), 5);
    expect(count(theme: 'unknown'), 0);
    expect(count(lowest: 2000), 0);
  });

  test('chooses at random, and the same for the same seed', () {
    final first = choose(count: 5);
    expect(first, hasLength(5));
    expect(ids(choose(count: 5)), ids(first));
    final seen = {for (var seed = 0; seed < 400; seed++) choose(count: 1, seed: seed).single.id};
    expect(seen.length, greaterThan(55));
    final pins = {
      for (var seed = 0; seed < 300; seed++) choose(count: 1, seed: seed, theme: 'pin').single.id,
    };
    expect(pins, hasLength(30));
  });

  test('finds nothing where there is nothing', () {
    expect(choose(lowest: 2000), isEmpty);
    expect(choose(highest: 100), isEmpty);
    expect(choose(theme: 'unknown'), isEmpty);
    expect(choose(theme: 'rare', lowest: 1001), isEmpty);
  });

  test('says if the file is no good, and never writes to it', () {
    final before = File(path).readAsBytesSync();
    choose();
    expect(File(path).readAsBytesSync(), before);
    File(path).writeAsStringSync('nonsense, and a lot of it' * 100);
    expect(choose, throwsA(isA<SqliteException>()));
    File(path).deleteSync();
    expect(choose, throwsA(isA<SqliteException>()));
    expect(File(path).existsSync(), isFalse);
  });
}
