import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/games.dart';
import '../support/puzzles.dart';
import '../support/spaced.dart';
import '../support/woodpecker.dart';

void main() {
  late ProviderContainer container;
  late DateTime now;

  setUp(() {
    now = DateTime(2026, 3, 1, 20);
    final database = prepareDatabase(sqlite3.openInMemory());
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(database.close);
    addTearDown(container.dispose);
  });

  TrainingState state() => container.read(trainingProvider);
  Training training() => container.read(trainingProvider.notifier);
  GameLibrary library() => container.read(gameLibraryProvider.notifier);
  void wait(int days) {
    now = DateTime(now.year, now.month, now.day + days, 8);
    training().refresh();
  }

  String addGame() {
    final game = readGame(operaGame).game;
    final [(:id, isNew: _)] = library().add([game]);
    library().setAnalysis(id, game, GameAnalysis.read(operaAnalysis));
    return id;
  }

  group('mistakes', () {
    test('come from the games in which the user is known', () {
      final id = addGame();
      expect(state().reviews(TrainingKind.mistake), isEmpty);
      library().setSide(id, Side.black);
      final due = state().due(TrainingKind.mistake);
      expect(due.map((review) => training().readMistake(review)!.move.node.numbered), [
        '6… Nf6',
        '9… b5',
      ]);
      // White made none.
      library().setSide(id, Side.white);
      expect(state().reviews(TrainingKind.mistake), isEmpty);
    });

    test('keep how well they are known when the game is analysed again', () {
      final id = addGame();
      library().setSide(id, Side.black);
      training().finishReview(
        TrainingKind.mistake,
        state().due(TrainingKind.mistake).first,
        isSolved: true,
      );
      library().setAnalysis(id, readGame(operaGame).game, GameAnalysis.read(operaAnalysis));
      expect(state().reviews(TrainingKind.mistake).map((it) => it.level).toSet(), {0, 1});
    });

    test('go with their game, and come back with it', () {
      final id = addGame();
      library().setSide(id, Side.black);
      final deleted = library().delete(id)!;
      expect(state().reviews(TrainingKind.mistake), isEmpty);
      library().restore(deleted);
      expect(state().reviews(TrainingKind.mistake), hasLength(2));
    });
  });

  test('something comes back later each time, until it is known', () {
    training().addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3'));
    for (final days in [1, 3, 7, 21]) {
      training().finishReview(
        TrainingKind.opening,
        state().due(TrainingKind.opening).single,
        isSolved: true,
      );
      wait(days - 1);
      expect(state().due(TrainingKind.opening), isEmpty, reason: '$days');
      wait(1);
      expect(state().due(TrainingKind.opening), hasLength(1), reason: '$days');
    }
    expect(state().known(TrainingKind.opening), 0);
    training().finishReview(
      TrainingKind.opening,
      state().due(TrainingKind.opening).single,
      isSolved: true,
    );
    expect(state().known(TrainingKind.opening), 1);
    wait(1000);
    expect(state().due(TrainingKind.opening), isEmpty);
  });

  test('something that goes wrong starts over tomorrow', () {
    training()
      ..finishTrap(Trap.legal, isSolved: true)
      ..finishTrap(Trap.legal, isSolved: true);
    expect(state().reviews(TrainingKind.trap).single.level, 2);
    training().finishTrap(Trap.legal, isSolved: false);
    expect(state().reviews(TrainingKind.trap).single.level, 0);
    expect(state().due(TrainingKind.trap), isEmpty);
    wait(1);
    expect(state().due(TrainingKind.trap), hasLength(1));
  });

  test('an opening can be removed, and is only there once', () {
    const line = OpeningLine(Side.black, 'e4 e5');
    training()
      ..addOpening(line)
      ..addOpening(line)
      ..addOpening(const OpeningLine(Side.white, 'e4 e5'));
    expect(state().reviews(TrainingKind.opening), hasLength(2));
    training().removeOpening(line);
    expect(state().reviews(TrainingKind.opening).single.item, 'white e4 e5');
  });

  test('puzzles change the rating', () {
    final puzzle = Puzzle.parse('id,1000,8/8/8/8/8/8/8/K1k5 w - - 0 1,a1a2 c1c2,endgame');
    expect(state().puzzleRating, initialPuzzleRating);
    expect(training().finishPuzzle(puzzle, isSolved: true), 60);
    expect(state().puzzleRating, 1060);
    expect(training().finishPuzzle(puzzle, isSolved: false), isNegative);
    expect(state().puzzles, hasLength(2));
  });

  test('counts every puzzle that was solved, and only those with a rating for it', () {
    expect(state().allPuzzles, (solved: 0, count: 0));
    training()
      ..finishPuzzle(shortPuzzle('a'), isSolved: true)
      ..finishOwnPuzzle('b', isSolved: false)
      ..finishTrap(Trap.legal, isSolved: true);
    final rating = state().puzzleRating;
    addSet(
      container.read(databaseProvider),
      [shortPuzzle('c'), shortPuzzle('d')],
      cycles: [
        [3, -4],
      ],
      now: now,
    );
    addSpacedSet(
      container.read(databaseProvider),
      [shortPuzzle('e')],
      log: {
        'e': [knew(3), missed(1), knew(0)],
      },
      now: now,
    );
    training().refresh();
    expect(state().allPuzzles, (solved: 4, count: 7));
    expect((state().puzzles.length, state().puzzleRating), (1, rating));
  });

  test('counts the days in a row', () {
    void train() => training().finishTrap(Trap.legal, isSolved: true);
    expect(state().daysInARow, 0);
    train();
    expect(state().daysInARow, 1);
    wait(1);
    // There is still time today.
    expect(state().daysInARow, 1);
    expect(state().doneToday, 0);
    train();
    train();
    expect(state().daysInARow, 2);
    expect(state().doneToday, 2);
    wait(2);
    expect(state().daysInARow, 0);
  });

  test('a database of version 0.4.0 keeps its games, and their mistakes are found', () {
    final old = sqlite3.openInMemory();
    addTearDown(old.close);
    prepareDatabase(old, upTo: 1);
    old.execute(
      'INSERT INTO games (id, pgn, result, moves, side, analysis, added_at, changed_at) '
      "VALUES ('a', ?, '1-0', 33, 'black', ?, 1, 1)",
      [operaGame, operaAnalysis],
    );
    prepareDatabase(old);
    final container = ProviderContainer(overrides: [databaseProvider.overrideWithValue(old)]);
    addTearDown(container.dispose);
    expect(container.read(trainingProvider).due(TrainingKind.mistake), hasLength(2));
  });
}
