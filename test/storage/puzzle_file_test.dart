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
    Set<String> themes = const {},
    Set<String> except = const {},
  }) => choosePuzzles((
    path: path,
    lowest: lowest,
    highest: highest,
    count: count,
    seed: seed,
    themes: themes,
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
    expect(ids(choose(themes: {'pin'})), {for (var i = 0; i < 60; i += 2) i});
    expect(ids(choose(themes: {'pin'}, lowest: 1005)), {50, 52, 54, 56, 58});
    expect(ids(choose(lowest: 1005, except: {'50', '51'})), {for (var i = 52; i < 60; i++) i});
    expect(ids(choose(themes: {'pin', 'rare', 'unknown'})), {7, for (var i = 0; i < 60; i += 2) i});
    expect(ids(choose(themes: {'fork', 'pin', 'rare'})), {for (var i = 0; i < 60; i++) i});
    final row = choose(themes: {'rare'}).single;
    expect(row.id, '7');
    expect(row.rating, 1000);
    expect(row.fen, startsWith('5rk1/'));
    expect(row.moves, 'g8f8 g6g7');
    expect(row.themes.toSet(), {'fork', 'rare'});
  });

  test('counts everything that fits', () {
    int count({int lowest = 0, int highest = 9999, Set<String> themes = const {}}) => countPuzzles((
      path: path,
      lowest: lowest,
      highest: highest,
      count: 1,
      seed: 0,
      themes: themes,
      except: const {'1'},
    ));
    expect(count(), 60);
    expect(count(lowest: 1002, highest: 1003), 20);
    expect(count(themes: {'pin'}), 30);
    expect(count(themes: {'pin'}, lowest: 1005), 5);
    expect(count(themes: {'unknown'}), 0);
    expect(count(themes: {'unknown', 'other'}), 0);
    // A puzzle about several of the themes is still one puzzle.
    expect(count(themes: {'pin', 'rare'}), 31);
    expect(count(themes: {'pin', 'fork', 'rare'}), 60);
    expect(count(themes: {'fork', 'pin'}, lowest: 1002, highest: 1003), 20);
    expect(count(lowest: 2000), 0);
  });

  test('chooses at random, and the same for the same seed', () {
    final first = choose(count: 5);
    expect(first, hasLength(5));
    expect(ids(choose(count: 5)), ids(first));
    final seen = {for (var seed = 0; seed < 400; seed++) choose(count: 1, seed: seed).single.id};
    expect(seen.length, greaterThan(55));
    final pins = {
      for (var seed = 0; seed < 300; seed++)
        choose(count: 1, seed: seed, themes: {'pin'}).single.id,
    };
    expect(pins, hasLength(30));
  });

  test('a puzzle about several of the themes is as likely as the others', () {
    // Of those with these themes, each other one has both.
    final counts = {for (var i = 0; i < 60; i++) '$i': 0};
    for (var seed = 0; seed < 3000; seed++) {
      final id = choose(count: 1, seed: seed, themes: {'pin', 'fork'}).single.id;
      counts[id] = counts[id]! + 1;
    }
    final withBoth = [for (var i = 0; i < 60; i += 2) counts['$i']!].reduce((a, b) => a + b);
    expect(withBoth, inInclusiveRange(1350, 1650));
    expect(counts.values, everyElement(inInclusiveRange(20, 90)));
  });

  test('finds nothing where there is nothing', () {
    expect(choose(lowest: 2000), isEmpty);
    expect(choose(highest: 100), isEmpty);
    expect(choose(themes: {'unknown'}), isEmpty);
    expect(choose(themes: {'rare'}, lowest: 1001), isEmpty);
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
