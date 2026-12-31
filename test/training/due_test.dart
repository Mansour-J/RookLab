import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/memory.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';
import 'package:rooklab/training/woodpecker.dart';
import 'package:sqlite3/sqlite3.dart';

import '../support/games.dart';
import '../support/puzzles.dart';
import '../support/spaced.dart';
import '../support/woodpecker.dart';

void main() {
  late Database database;
  late ProviderContainer container;
  late DateTime now;

  setUp(() {
    now = DateTime(2026, 12, 31, 12);
    database = openTemporaryDatabase();
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        clockProvider.overrideWithValue(() => now),
      ],
    );
  });
  tearDown(() {
    container.dispose();
    database.close();
  });

  Training training() => container.read(trainingProvider.notifier);
  List<Puzzle> some(String name, int count) => [
    for (var i = 0; i < count; i++) shortPuzzle('$name$i'),
  ];

  /// Adds a set of ten with this [name], of which so many were seen on earlier days and are due, and so many are not.
  void addSpaced(String name, {int due = 0, int known = 0, SpacedPlan plan = const SpacedPlan()}) {
    addSpacedSet(
      database,
      some(name, 10),
      name: name,
      plan: plan,
      log: {
        for (var i = 0; i < due; i++) '$name$i': [knew(9)],
        for (var i = due; i < due + known; i++) '$name$i': [knew(9), knew(1)],
      },
      now: now = now.add(const Duration(seconds: 1)),
      id: name,
    );
    container.invalidate(spacedProvider);
  }

  String addMistakes() {
    final library = container.read(gameLibraryProvider.notifier);
    final game = readGame(operaGame).game;
    final [(:id, isNew: _)] = library.add([game]);
    library
      ..setAnalysis(id, game, GameAnalysis.read(operaAnalysis))
      ..setSide(id, Side.black);
    return id;
  }

  Waiting waiting([DuePart part = DuePart.withoutMistakes]) =>
      container.read(waitingProvider(part));
  List<Due> allDue() => container.read(dueProvider);
  List<Due> due(DuePart part) => container.read(duePartProvider(part));
  void answer(String set, String puzzle, {bool isSolved = true}) => container
      .read(spacedProvider.notifier)
      .finish(set, shortPuzzle(puzzle), isSolved: isSolved, time: const Duration(seconds: 20));

  test('a page can be about the mistakes alone, or about everything but them', () {
    addMistakes();
    training().addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3'));
    addSpaced('set', due: 2);
    expect(allDue(), hasLength(5));
    expect(due(DuePart.mistakes), everyElement(isA<DueMistake>()));
    expect(due(DuePart.mistakes), hasLength(2));
    expect(due(DuePart.withoutMistakes), allDue().sublist(2));
  });

  group('the new puzzles of a set for today', () {
    test('are no more than its plan has room for beside what is due', () {
      const plan = SpacedPlan(inOneGo: 6, atOnce: 30);
      addSpaced('set', due: 2, plan: plan);
      expect(waiting().fresh!.puzzles.map((it) => it.puzzle.id), ['set2', 'set3', 'set4', 'set5']);
      // What was done today counts too, so there are not more of them after a training.
      answer('set', 'set0');
      answer('set', 'set1', isSolved: false);
      expect(waiting().fresh!.puzzles, hasLength(4));
      for (final id in ['set2', 'set3', 'set4', 'set5']) {
        answer('set', id);
      }
      expect(waiting().fresh, isNull);
      now = now.add(const Duration(days: 1));
      training().refresh();
      expect(waiting().fresh, isNotNull);
    });

    test('are no more than the user wants in one go, and then come the others', () {
      final plan = withDaily(const SpacedPlan(), 8).change(inOneGo: 5);
      final daily = dailyWith(plan);
      expect(daily, inExclusiveRange(5, 10));
      addSpaced('set', plan: plan);
      final first = waiting().fresh!.puzzles;
      expect(first, hasLength(5));
      for (final it in first) {
        answer('set', it.puzzle.id);
      }
      expect(waiting().fresh!.puzzles, hasLength(daily - 5));
    });

    test('are none while too many are being learned', () {
      addSpaced('set', due: 3, plan: const SpacedPlan(atOnce: 3));
      expect(waiting().fresh, isNull);
    });

    test('are there for one set at a time, and first for one that was begun', () {
      addSpaced('untouched');
      addSpaced('begun', known: 1, plan: const SpacedPlan(inOneGo: 1, atOnce: 5));
      expect(waiting().fresh!.set.id, 'begun');
      answer('begun', 'begun1');
      expect(waiting().fresh!.set.id, 'untouched');
    });
  });

  test('of several cycles, the one that the user worked on last can go on', () {
    expect(waiting(), (fresh: null, cycle: null));
    for (final (name, cycles) in [
      (
        'older',
        <List<Went>>[
          [3, null],
        ],
      ),
      (
        'later',
        <List<Went>>[
          [3, 3],
          [4, null],
        ],
      ),
      (
        'done',
        <List<Went>>[
          [3, 3],
        ],
      ),
      ('not begun', <List<Went>>[]),
    ]) {
      now = now.add(const Duration(minutes: 1));
      addSet(database, some(name, 2), name: name, cycles: cycles, now: now);
    }
    container.invalidate(woodpeckerProvider);
    expect(waiting().cycle!.name, 'later');
    expect(waiting(DuePart.mistakes), (fresh: null, cycle: null));
  });

  test('knows what comes back tomorrow', () {
    addSpaced('set', due: 2);
    training().finishTrap(Trap.legal, isSolved: true);
    container.listen(dueTomorrowProvider, (_, _) {});
    List<Due> tomorrow() => container.read(dueTomorrowProvider);
    // With what is not done today.
    expect(tomorrow().whereType<DuePuzzle>(), hasLength(2));
    answer('set', 'set0', isSolved: false);
    answer('set', 'set1');
    expect(tomorrow().whereType<DuePuzzle>().map((it) => it.puzzle.puzzle.id), ['set0']);
    expect(tomorrow().whereType<DueTrap>(), hasLength(1));
    expect(allDue(), isEmpty);
  });

  group('the board with which something begins', () {
    Future<FirstBoard?> boardOf(Due due) => container.read(firstBoardProvider(due).future);

    test('is that before the mistake, and does not say what was played', () async {
      final id = addMistakes();
      final first = due(DuePart.mistakes).first;
      final board = (await boardOf(first))!;
      expect((board.side, board.lastMove), (Side.black, null));
      final mistake = training().readMistake((first as DueMistake).review)!;
      expect(board.fen, mistake.move.positionBefore.fen);
      // Without the game, there is nothing to show.
      container.read(gameLibraryProvider.notifier).delete(id);
      container.invalidate(firstBoardProvider);
      expect(await boardOf(first), isNull);
    });

    test('has the first move of the other side on it, as the user will see it', () async {
      addSpaced('set', due: 1);
      final puzzle = (await boardOf(allDue().single))!;
      expect(puzzle.fen, startsWith('6k1/5ppp/8/8/8/8/1r3PPP/3R2K1 w'));
      expect((puzzle.lastMove!.uci, puzzle.side), ('a2b2', Side.white));

      final opening = OpeningLine(Side.black, 'e4 c5 Nf3');
      training().addOpening(opening);
      final board = (await boardOf(
        DueOpening(container.read(trainingProvider).reviews(TrainingKind.opening).single),
      ))!;
      expect((board.lastMove!.uci, board.side), ('e2e4', Side.black));
      final trap = (await boardOf(const DueTrap(Trap.legal)))!;
      expect(trap.side, Trap.legal.start().side);
    });

    test('is that of a position in a repertoire', () async {
      final repertoire = Repertoire(Side.white, readGame('1. d4 d5 2. c4 *').game);
      container.read(savedRepertoiresProvider.notifier).add('White', repertoire);
      final saved = container.read(savedRepertoiresProvider).single;
      final second = saved.repertoire.positions.last;
      final board = (await boardOf(DuePosition(saved, second)))!;
      expect(board.fen, startsWith('rnbqkbnr/ppp1pppp/8/3p4/3P4/8/PPP1PPPP/RNBQKBNR w'));
      expect((board.lastMove?.uci, board.side), ('d7d5', Side.white));
    });
  });
}
