import 'package:dartchess/dartchess.dart' show Move, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/study_training.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';
import 'package:rooklab/training/woodpecker.dart';

/// Something that should be repeated today, and can be.
sealed class Due {
  const Due();

  /// What it is about. Two of the same class with the same name are the same, whenever they were due.
  String get _name;

  @override
  bool operator ==(Object other) =>
      other is Due && other.runtimeType == runtimeType && other._name == _name;

  @override
  int get hashCode => Object.hash(runtimeType, _name);
}

/// A mistake from a game of the user. [Training.readMistake] reads it.
final class DueMistake extends Due {
  const DueMistake(this.review);

  final ReviewRow review;

  @override
  String get _name => '${review.gameId} ${review.item}';
}

final class DueOpening extends Due {
  const DueOpening(this.review);

  final ReviewRow review;

  OpeningLine get line => OpeningLine.parse(review.item);

  @override
  String get _name => review.item;
}

/// A position from the repertoire [saved]. If it is in several of them, this is the oldest.
final class DuePosition extends Due {
  const DuePosition(this.saved, this.position);

  final SavedRepertoire saved;
  final RepertoirePosition position;

  @override
  String get _name => position.item;
}

/// A [card] of a study of the user.
final class DueStudy extends Due {
  const DueStudy(this.card);

  final StudyCard card;

  @override
  String get _name => '${card.study.id} ${card.name}';
}

final class DueTrap extends Due {
  const DueTrap(this.trap);

  final Trap trap;

  @override
  String get _name => trap.name;
}

/// A [puzzle] of a [set] that comes back by spaced repetition.
final class DuePuzzle extends Due {
  const DuePuzzle(this.set, this.puzzle);

  final SpacedSet set;
  final SpacedPuzzle puzzle;

  @override
  String get _name => '${set.id} ${puzzle.puzzle.id}';
}

/// What a page that repeats things is about.
enum DuePart {
  /// Only the mistakes from the user's own games.
  mistakes,

  /// Everything but those.
  withoutMistakes;

  bool _has(Due due) => switch (this) {
    mistakes => due is DueMistake,
    withoutMistakes => due is! DueMistake,
  };
}

/// All that is due today, in the order in which it is trained: the mistakes, the openings, the positions from the
/// repertoires, the studies, the traps, and the puzzles. Of each kind, that which has been waiting the longest comes first, but the
/// puzzles of a set are in the order that the user has chosen.
///
/// What cannot be trained is not there, so a number on a page is that of the exercises that follow it.
final dueProvider = Provider<List<Due>>(_dueIn);

/// The same for a page that is only about a part of it.
final duePartProvider = Provider.family<List<Due>, DuePart>(
  (ref, part) => List.unmodifiable(ref.watch(dueProvider).where(part._has)),
);

/// What will be due tomorrow, with all that is not done today.
final dueTomorrowProvider = Provider.autoDispose<List<Due>>((ref) => _dueIn(ref, days: 1));

List<Due> _dueIn(Ref ref, {int days = 0}) {
  final state = ref.watch(trainingProvider);
  final analysed = {
    for (final row in ref.watch(gameLibraryProvider))
      if (row.isAnalysed) row.id,
  };
  final positions = <String, DuePosition>{};
  for (final saved in ref.watch(savedRepertoiresProvider)) {
    for (final position in saved.repertoire.positions) {
      positions.putIfAbsent(position.item, () => DuePosition(saved, position));
    }
  }
  final traps = Trap.values.asNameMap();
  return List.unmodifiable([
    for (final review in state.due(TrainingKind.mistake, inDays: days))
      if (analysed.contains(review.gameId)) DueMistake(review),
    for (final review in state.due(TrainingKind.opening, inDays: days)) DueOpening(review),
    for (final review in state.due(TrainingKind.repertoire, inDays: days)) ?positions[review.item],
    for (final card in ref.watch(studyCardsProvider).dueOn(dayAfter(state.today, days)))
      DueStudy(card),
    for (final review in state.due(TrainingKind.trap, inDays: days))
      if (traps[review.item] case final trap?) DueTrap(trap),
    for (final set in ref.watch(spacedProvider))
      for (final puzzle in set.dueOn(dayAfter(state.today, days))) DuePuzzle(set, puzzle),
  ]);
}

/// How many are trained at a time. More is no longer training.
const maxAtOnce = 20;

/// What the user can go on with once all that is due is done. Nobody has to, so none of it is [Due].
typedef Waiting = ({
  /// The new puzzles of a set for today, but no more than the user wants in one go. The others wait until these are done.
  ({SpacedSet set, List<SpacedPuzzle> puzzles})? fresh,

  /// A set with a cycle that the user is in.
  WoodpeckerSet? cycle,
});

/// Of several sets, there is only one of each kind. With the new puzzles of one done, or its cycle, the next is here.
/// So nobody has to choose from a list, or finds the new puzzles of all sets in a heap.
///
/// After the mistakes alone there is nothing else, because they are about the games of the user.
final waitingProvider = Provider.family<Waiting, DuePart>((ref, part) {
  if (part == DuePart.mistakes) return (fresh: null, cycle: null);
  final today = ref.watch(trainingProvider.select((state) => state.today));
  final sets = ref.watch(spacedProvider);
  final fresh = [
    // What the user has begun comes before a set that they have only made.
    for (final set in [...sets.where((it) => it.isBegun), ...sets.where((it) => !it.isBegun)])
      if (set.newOn(today).take(set.plan.inOneGo).toList() case final puzzles
          when puzzles.isNotEmpty)
        (set: set, puzzles: puzzles),
  ];
  final open = ref.watch(woodpeckerProvider).where((set) => set.open != null).toList()
    // The one that they worked on last.
    ..sort((a, b) => b.open!.lastAt.compareTo(a.open!.lastAt));
  return (fresh: fresh.firstOrNull, cycle: open.firstOrNull);
});

/// The board when it is the user's turn for the first time.
typedef FirstBoard = ({String fen, Move? lastMove, Side side});

/// With which board something begins. That is the question and never the answer. Null if it cannot be read.
final firstBoardProvider = FutureProvider.autoDispose.family<FirstBoard?, Due>((ref, due) async {
  final training = ref.read(trainingProvider.notifier);
  // For a mistake, its whole game has to be read. The page that shows the board does not wait for that.
  await null;
  return switch (due) {
    DueMistake(:final review) => switch (training.readMistake(review)?.move.positionBefore) {
      final position? => (fen: position.fen, lastMove: null, side: position.turn),
      null => null,
    },
    DueOpening(:final line) => _boardOf(line.start()),
    DuePosition(:final position) => _boardOf(position.start()),
    DueStudy(:final card) => switch (card.start()) {
      final exercise? => _boardOf(exercise),
      null => (fen: card.study.game.position.fen, lastMove: null, side: card.study.side),
    },
    DueTrap(:final trap) => _boardOf(trap.start()),
    DuePuzzle(:final puzzle) => _boardOf(puzzle.puzzle.start()),
  };
});

FirstBoard _boardOf(Exercise exercise) {
  final game = (exercise.isAnswerDue ? exercise.answer() : exercise).game;
  return (fen: game.position.fen, lastMove: game.moves.lastOrNull?.onBoard, side: exercise.side);
}
