// Checks the files that come with the app. A mistake in them would only show when somebody meets it.
import 'dart:io';
import 'dart:math';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/played_move.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';

String _read(String name) => File('assets/training/$name').readAsStringSync();

void main() {
  final puzzles = [for (final line in _read('puzzles.csv').trim().split('\n')) Puzzle.parse(line)];
  final book = OpeningBook.parse(book: _read('book.txt'), names: _read('openings.tsv'));

  group('puzzles', () {
    test('there are enough of every level and theme, and none is there twice', () {
      expect(puzzles, hasLength(12000));
      expect({for (final puzzle in puzzles) puzzle.id}, hasLength(puzzles.length));
      for (var level = 400; level < 2800; level += 100) {
        expect(puzzles.where((it) => it.rating ~/ 100 * 100 == level), hasLength(500));
      }
      for (final theme in PuzzleTheme.values) {
        expect(puzzles.where((it) => it.themes.contains(theme)).length, greaterThan(500));
      }
    });

    test('each can be solved by its own solution', () {
      for (final puzzle in puzzles) {
        var exercise = puzzle.start();
        while (!exercise.isDone) {
          exercise = exercise.isAnswerDue
              ? exercise.answer()
              : exercise.attempt(exercise.solution.move);
        }
        expect(exercise.game.moves.last.side, exercise.side, reason: puzzle.id);
        final mates = {PuzzleTheme.mateIn1, PuzzleTheme.mateIn2, PuzzleTheme.mateIn3};
        if (puzzle.themes.intersection(mates).isNotEmpty) {
          expect(exercise.game.position.isCheckmate, isTrue, reason: puzzle.id);
        }
      }
    });

    Future<Puzzle?> choose({int rating = 1500, Set<String> done = const {}, PuzzleTheme? theme}) =>
        choosePuzzle(
          PuzzlesInMemory(() async => puzzles),
          rating: rating,
          done: done,
          theme: theme,
          random: Random(1),
        );

    test('are chosen to fit', () async {
      expect((await choose())!.rating, inInclusiveRange(1425, 1575));
      expect((await choose(theme: PuzzleTheme.pin))!.themes, contains(PuzzleTheme.pin));
      // Nobody is too weak or too strong.
      expect((await choose(rating: 100))!.rating, lessThan(500));
      expect((await choose(rating: 3200))!.rating, greaterThan(2600));
    });

    test('do not come twice until all are done', () async {
      final near = {
        for (final puzzle in puzzles)
          if ((puzzle.rating - 1500).abs() <= 75) puzzle.id,
      };
      expect(near, isNot(contains((await choose(done: near))!.id)));
      expect(await choose(done: {for (final puzzle in puzzles) puzzle.id}), isNotNull);
      final nothing = PuzzlesInMemory(() async => const []);
      expect(await choosePuzzle(nothing, rating: 1500, done: {}, random: Random(1)), isNull);
    });
  });

  test('the puzzle rating follows the results', () {
    int after({required bool isSolved, int puzzleRating = 1000, int puzzlesDone = 0}) =>
        puzzleRatingAfter(
          rating: 1000,
          puzzleRating: puzzleRating,
          isSolved: isSolved,
          puzzlesDone: puzzlesDone,
        );
    expect(after(isSolved: true), 1060);
    expect(after(isSolved: false), 940);
    expect(after(isSolved: true, puzzlesDone: 50), 1012);
    expect(after(isSolved: true, puzzleRating: 1400), greaterThan(1100));
    expect(after(isSolved: false, puzzleRating: 1400), greaterThan(980));
  });

  group('the opening book', () {
    test('knows the first moves, and how the games ended', () {
      final start = book[Chess.initial]!;
      expect(start.moves.first.san, 'e4');
      expect(start.moves.first.games, greaterThan(10000));
      expect(start.moves, hasLength(20));
      expect(start.name, isNull);
    });

    test('names an opening however it is reached, and after it has ended', () {
      final ruyLopez = Opening.gameOf('e4 e5 Nf3 Nc6 Bb5');
      expect(book.nameOf(ruyLopez), (eco: 'C60', name: 'Ruy Lopez'));
      expect(book.nameOf(Opening.gameOf('Nf3 Nc6 e4 e5 Bb5')), (eco: 'C60', name: 'Ruy Lopez'));
      final later = Opening.gameOf('e4 e5 Nf3 Nc6 Bb5 Ke7 Ke2');
      expect(book[later.position], isNull);
      expect(book.nameOf(later)!.name, startsWith('Ruy Lopez'));
      expect(book.nameOf(Game()), isNull);
    });

    test('every opening and every move in it can be played', () {
      for (final opening in book.openings) {
        expect(book[opening.game.position]?.name, isNotNull, reason: opening.name);
      }
      for (final line in _read('book.txt').trim().split('\n')) {
        final key = line.substring(0, line.indexOf('|'));
        final position = Chess.fromSetup(Setup.parseFen('$key 0 1'), ignoreImpossibleCheck: true);
        final found = book[position];
        expect(found, isNotNull, reason: key);
        for (final move in found!.moves) {
          expect(position.parseSan(move.san), isNotNull, reason: '$key: ${move.san}');
        }
      }
    });

    test('finds openings by words and codes, the main ones first', () {
      expect(book.search('sicilian naj').first.name, 'Sicilian Defense: Najdorf Variation');
      expect(book.search('b90'), isNotEmpty);
      expect(book.search('no such opening'), isEmpty);
    });

    test('a line for training can be written and read', () {
      final line = OpeningLine.of(Opening.gameOf('e4 c5 Nf3'), Side.black)!;
      expect('$line', 'black e4 c5 Nf3');
      expect(OpeningLine.parse('$line'), line);
      expect(line.start().isAnswerDue, isTrue);
      expect(OpeningLine.of(Opening.gameOf('e4'), Side.black), isNull);
      expect(OpeningLine.of(Game(), Side.white), isNull);
    });
  });
}
