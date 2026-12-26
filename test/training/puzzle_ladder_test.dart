import 'dart:math';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/training/puzzle_ladder.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';

import '../support/puzzles.dart';

class _Broken implements PuzzleSource {
  @override
  dynamic noSuchMethod(Invocation invocation) => Future<List<Puzzle>>.error(StateError('broken'));
}

const _steps = <LadderStep>[
  (lowest: 1000, highest: 1100, count: 3),
  (lowest: 1200, highest: 1300, count: 2),
];

Future<List<Puzzle>> _climb(PuzzleLadder ladder, [int most = 1000]) async {
  final puzzles = <Puzzle>[];
  while (puzzles.length < most) {
    final puzzle = await ladder.next();
    if (puzzle == null) break;
    puzzles.add(puzzle);
  }
  return puzzles;
}

void main() {
  PuzzleLadder ladder(
    List<Puzzle> puzzles, {
    Side? side,
    int climbed = 0,
    Set<String> seen = const {},
  }) => PuzzleLadder(
    PuzzlesInMemory(() async => puzzles),
    steps: _steps,
    random: Random(1),
    side: side,
    climbed: climbed,
    seen: seen,
  );

  final easy = [for (var i = 0; i < 9; i++) shortPuzzle('e$i', rating: 1100 - i * 10)];
  final hard = [for (var i = 0; i < 9; i++) shortPuzzle('h$i', rating: 1300 - i * 10)];

  test('puzzles get harder, as many of each step as it says', () async {
    final ratings = [
      for (final it in await _climb(ladder([...hard, ...easy]), 5)) it.rating,
    ];
    expect(ratings, [...ratings]..sort());
    expect(ratings.where((it) => it <= 1100), hasLength(3));
    expect(ratings.where((it) => it >= 1200), hasLength(2));
  });

  test('after the last step comes what is left, and nothing twice', () async {
    final puzzles = await _climb(ladder([...hard, ...easy]));
    expect({for (final it in puzzles) it.id}, hasLength(18));
    expect(puzzles, hasLength(18));
  });

  test('steps without puzzles are left out', () async {
    expect((await _climb(ladder(hard), 1)).single.rating, greaterThanOrEqualTo(1200));
    expect(await _climb(ladder([])), isEmpty);
    expect(await _climb(ladder([shortPuzzle('far', rating: 2500)])), hasLength(1));
  });

  test('can be for one side only', () async {
    final black = [for (var i = 0; i < 9; i++) shortPuzzle('b$i', side: Side.black)];
    final puzzles = await _climb(ladder([...black, ...easy], side: Side.white));
    expect({for (final it in puzzles) it.start().side}, {Side.white});
    expect(puzzles, hasLength(9));
    expect(await _climb(ladder(black, side: Side.white)), isEmpty);
  });

  test('goes on where it was', () async {
    final puzzles = await _climb(ladder([...easy, ...hard], climbed: 4, seen: {'h0', 'h1'}));
    expect(puzzles.first.rating, inInclusiveRange(1200, 1300));
    expect(puzzles.map((it) => it.id), isNot(contains('h0')));
    expect(puzzles, hasLength(16));
  });

  test('ends when the puzzles cannot be read', () async {
    final report = FlutterError.onError;
    final errors = <FlutterErrorDetails>[];
    FlutterError.onError = errors.add;
    addTearDown(() => FlutterError.onError = report);
    final broken = PuzzleLadder(_Broken(), steps: _steps, random: Random(1));
    expect(await broken.next(), isNull);
    expect(errors, hasLength(1));
  });
}
