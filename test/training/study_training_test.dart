import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/studies/study_cards.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/study_training.dart';
import 'package:rooklab/training/training.dart';

void main() {
  late ProviderContainer container;
  late DateTime now;

  setUp(() {
    now = DateTime(2027, 1, 2, 10);
    final database = openTemporaryDatabase();
    addTearDown(database.close);
    container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
  });

  String add(String pgn, CardKind? cards, {Side side = Side.white, String name = 'Mine'}) =>
      container
          .read(studiesProvider.notifier)
          .add(name: name, game: readGame(pgn).game, side: side, cards: cards);

  StudyCards cards() => container.read(studyCardsProvider);
  StudyTraining training() => container.read(studyCardsProvider.notifier);

  /// Goes so many days on.
  void wait(int days) {
    now = DateTime(now.year, now.month, now.day + days, now.hour);
    container.read(trainingProvider.notifier).refresh();
  }

  const spanish = '1. e4 e5 (1... c5 2. Nf3) 2. Nf3 Nc6 3. Bb5 *';

  test('asks for the move in each position', () {
    final id = add(spanish, CardKind.opening);
    expect(cards().of(id), hasLength(4));
    final first = cards().of(id).first.start()!;
    expect(first.solution.san, 'e4');
    expect(first.side, Side.white);
  });

  test('asks for every line, or for one of them', () {
    final all = add(spanish, CardKind.lines);
    expect([for (final card in cards().of(all)) card.start()!.line.length], [5, 3]);
    final one = add(spanish, CardKind.oneLine);
    expect(cards().of(one).single.start()!.line.length, anyOf(5, 3));
    expect(cards().of(one).single.name, isEmpty);
  });

  test('has one card for a goal, and none for a study that is not trained', () {
    final goal = add('4k3/8/8/8/8/8/4P3/4K3 w - - 0 1', CardKind.goal);
    expect(cards().of(goal).single.start(), isNull);
    final others = [add(spanish, null), add('7k/5KQ1/8/8/8/8/8/8 b - - 0 1', CardKind.goal)];
    expect([for (final id in others) cards().of(id)], [isEmpty, isEmpty]);
    final empty = container
        .read(studiesProvider.notifier)
        .add(name: 'Empty', game: Game(), side: Side.white, cards: CardKind.oneLine);
    expect(cards().of(empty), isEmpty);
  });

  test('comes back later each time that it is known, and tomorrow if it is not', () {
    final id = add(spanish, CardKind.oneLine);
    StudyCard card() => cards().of(id).single;
    expect((card().isNew, card().dueOn, card().stage), (true, null, SpacedStage.fresh));

    training().finish(card(), isSolved: true);
    expect(card().isNew, isFalse);
    final first = daysBetween(now, card().dueOn!);
    expect(first, greaterThan(1));
    expect(container.read(dueProvider), isEmpty);

    wait(first);
    expect(container.read(dueProvider), [DueStudy(card())]);
    training().finish(card(), isSolved: true);
    expect(daysBetween(now, card().dueOn!), greaterThan(first));
    expect(container.read(dueProvider), isEmpty);

    training().finish(card(), isSolved: false);
    expect(daysBetween(now, card().dueOn!), 1);
    expect(container.read(dueTomorrowProvider), [DueStudy(card())]);
    for (var i = 0; i < 8; i++) {
      wait(daysBetween(now, card().dueOn!));
      training().finish(card(), isSolved: true);
    }
    expect(card().stage, SpacedStage.mastered);

    training().restart(id);
    expect(card().isNew, isTrue);
  });

  test('keeps what is known when the study gets other moves', () {
    final id = add(spanish, CardKind.opening);
    training().finish(cards().of(id).first, isSolved: true);
    container
        .read(studiesProvider.notifier)
        .change(id, (study) => study.copyWith(game: readGame('1. e4 e6 2. d4 *').game));
    expect([for (final card in cards().of(id)) card.isNew], [false, true]);
  });

  test('trains what is due, then what is new, and otherwise all of it', () {
    final one = add(spanish, CardKind.lines);
    final other = add(spanish, CardKind.oneLine);
    List<StudyCard> all() => cards().trainingOf([one, other], dayOf(now));
    expect(all(), hasLength(3));
    training().finish(cards().of(other).single, isSolved: false);
    expect(all(), hasLength(2));
    wait(1);
    expect(all().first.study.id, other);
    for (final card in all()) {
      training().finish(card, isSolved: true);
    }
    expect(all(), hasLength(3));
  });

  test('counts as training, but not as a puzzle', () {
    final id = add(spanish, CardKind.oneLine);
    training().finish(cards().of(id).single, isSolved: true);
    final state = container.read(trainingProvider);
    expect((state.doneToday, state.daysInARow, state.isEmpty), (1, 1, false));
    expect(state.allPuzzles.count, 0);
  });

  test('shows the board with which a card begins', () async {
    final line = add(spanish, CardKind.oneLine, side: Side.black);
    final goal = add('4k3/8/8/8/8/8/4P3/4K3 w - - 0 1', CardKind.goal);
    Future<FirstBoard?> boardOf(String id) {
      final provider = firstBoardProvider(DueStudy(cards().of(id).single));
      container.listen(provider, (_, _) {});
      return container.read(provider.future);
    }

    final first = (await boardOf(line))!;
    expect((first.lastMove?.uci, first.side), ('e2e4', Side.black));
    expect((await boardOf(goal))!.fen, '4k3/8/8/8/8/8/4P3/4K3 w - - 0 1');
  });

  test('understands how a goal is written, and everything else as usual', () {
    const goal = StudyGoal(GoalAim.hold, moves: 20);
    expect(StudyGoal.parse(goal.write()), goal);
    expect(goal.hashCode, StudyGoal.parse(goal.write()).hashCode);
    const usual = StudyGoal(GoalAim.win);
    for (final text in [null, '', '{', '[]', '{"aim": "what", "moves": 10}']) {
      expect(StudyGoal.parse(text), usual);
    }
    expect(StudyGoal.parse('{"aim": "mate", "moves": 999}').moves, 50);
  });
}
