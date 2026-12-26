import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';

void main() {
  Puzzle puzzle(String id, int rating, String themes) =>
      Puzzle.parse('$id,$rating,5rk1/7p/6PK/5P2/8/8/8/8 b - - 4 62,g8f8 g6g7,$themes');
  final source = PuzzlesInMemory(
    () async => [
      puzzle('a', 500, 'fork'),
      puzzle('b', 600, 'pin'),
      puzzle('c', 700, 'fork'),
      puzzle('d', 800, 'fork'),
    ],
  );

  Future<Set<String>> choose({
    int count = 9,
    PuzzleTheme? theme,
    Set<String> except = const {},
  }) async {
    final puzzles = await source.choose(
      lowest: 500,
      highest: 700,
      count: count,
      random: Random(1),
      theme: theme,
      except: except,
    );
    return {for (final puzzle in puzzles) puzzle.id};
  }

  test('chooses by rating, theme, and what was there before', () async {
    expect(await choose(), {'a', 'b', 'c'});
    expect(await choose(count: 2), hasLength(2));
    expect(await choose(theme: PuzzleTheme.fork), {'a', 'c'});
    expect(await choose(except: {'a', 'c'}), {'b'});
    expect(await choose(except: {'a', 'b', 'c'}), isEmpty);
  });
}
