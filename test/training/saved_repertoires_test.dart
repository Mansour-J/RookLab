import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/training.dart';
import 'package:sqlite3/sqlite3.dart';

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

  SavedRepertoires saved() => container.read(savedRepertoiresProvider.notifier);
  Repertoire repertoireOf(String moves, {Side side = Side.white}) =>
      Repertoire(side, readGame(moves).game);

  /// The names and the moves, as they are after a restart.
  Map<String, List<String>> stored() {
    container.invalidate(savedRepertoiresProvider);
    return {
      for (final (id: _, :name, :repertoire) in container.read(savedRepertoiresProvider))
        name: [for (final line in repertoire.lines) line.line.map((move) => move.uci).join(' ')],
    };
  }

  group('repertoires', () {
    test('are kept with their variations', () {
      final id = saved().add('Open games', repertoireOf('1. e4 e5 (1... c5 2. c3) 2. Nf3 *'));
      expect(stored(), {
        'Open games': ['e2e4 e7e5 g1f3', 'e2e4 c7c5 c2c3'],
      });
      saved().rename(id, 'King pawn');
      saved().change(id, readGame('1. e4 e6 2. d4 *').game);
      expect(stored(), {
        'King pawn': ['e2e4 e7e6 d2d4'],
      });
      expect(saved().find(id)!.repertoire.side, Side.white);
    });

    test('can be brought back where they were', () {
      final first = saved().add('First', repertoireOf('1. e4 *'));
      saved().add('Second', repertoireOf('1. d4 *'));
      final undo = saved().delete(first);
      expect(stored().keys, ['Second']);
      expect(saved().find(first), isNull);
      undo();
      expect(container.read(savedRepertoiresProvider).map((it) => it.name), ['First', 'Second']);
      expect(stored().keys, ['First', 'Second']);
    });

    test('that are gone cannot be changed', () {
      saved()
        ..rename('gone', 'Name')
        ..change('gone', Game())
        ..delete('gone')();
      expect(stored(), isEmpty);
    });

    test('keep the position in which they begin', () {
      const fen = '4k3/8/8/8/8/8/4P3/4K3 w - - 0 1';
      final id = saved().add('Ending', repertoireOf('[SetUp "1"]\n[FEN "$fen"]\n\n1. e4 *'));
      expect(stored().keys, ['Ending']);
      expect(saved().find(id)!.repertoire.game.start.position.fen, fen);
    });
  });

  group('training', () {
    List<String> names(List<RepertoirePosition> positions) => [
      for (final position in positions) position.start().solution.san,
    ];

    /// The answer that is asked for, after the move of the other side.
    String answerOf(RepertoirePosition position) {
      var exercise = position.start();
      if (exercise.isAnswerDue) exercise = exercise.answer();
      return exercise.solution.san;
    }

    test('asks from the first moves on, and each position once', () {
      final repertoire = repertoireOf('1. d4 (1. Nf3 d5 2. d4) 1... d5 (1... Nf6 2. c4) 2. Nf3 *');
      expect(repertoire.positions.map(answerOf), ['d4', 'Nf3', 'c4', 'd4']);
      expect(names(repertoire.positions), ['d4', 'd5', 'Nf6', 'd5']);
    });

    test('takes every answer in the repertoire', () {
      final position = repertoireOf('1. e4 e5 2. Nf3 (2. Bc4) *').positions.last;
      for (final (move, isRight) in [('g1f3', true), ('f1c4', true), ('d2d4', false)]) {
        final exercise = position.start().answer().attempt(Move.parse(move)!);
        expect(exercise.isDone, isRight, reason: move);
        expect(exercise.hasFailed, !isRight, reason: move);
      }
      final first = repertoireOf('1. e4 (1. d4) *').positions.single;
      expect(first.start().attempt(Move.parse('d2d4')!).isDone, isTrue);
    });

    test('has lines that end with a move of the user', () {
      final repertoire = repertoireOf('1. e4 e5 2. Nf3 (2. f4 exf4) *', side: Side.black);
      expect(repertoire.lines.map((it) => it.line.length), [2, 4]);
      expect(repertoireOf('1. e4 *', side: Side.black).lines, isEmpty);
    });

    test('brings back what was met, and keeps it when other moves are added', () {
      final training = container.read(trainingProvider.notifier);
      ({List<String> due, List<String> unseen, int known}) today(Repertoire repertoire) {
        final it = container.read(trainingProvider).positionsIn(repertoire);
        return (
          due: it.due.map(answerOf).toList(),
          unseen: it.unseen.map(answerOf).toList(),
          known: it.known,
        );
      }

      final small = repertoireOf('1. e4 e5 2. Nf3 *');
      expect(today(small).unseen, ['e4', 'Nf3']);
      training
        ..finishPosition(small.positions.first, isSolved: true)
        ..finishPosition(small.positions.last, isSolved: false);
      expect(today(small).due, isEmpty);
      expect(today(small).unseen, isEmpty);

      now = DateTime(2026, 3, 2, 8);
      training.refresh();
      final larger = repertoireOf('1. e4 e5 (1... c5 2. c3) 2. Nf3 *');
      expect(today(larger).due, unorderedEquals(['e4', 'Nf3']));
      expect(today(larger).unseen, ['c3']);
      // The same position for the other side is something else.
      expect(today(repertoireOf('1. e4 e5 *', side: Side.black)).unseen, ['e5']);
      // What was taken out is not asked any more, but is not forgotten either.
      expect(today(repertoireOf('1. e4 *')).due, ['e4']);

      for (var time = 0; time < 5; time++) {
        training.finishPosition(small.positions.first, isSolved: true);
      }
      expect(today(larger).known, 1);
      expect(container.read(trainingProvider).attempts.map((it) => it.kind).toSet(), {
        TrainingKind.repertoire,
      });
    });
  });
}
