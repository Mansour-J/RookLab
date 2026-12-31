import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';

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

/// All that is due today, in the order in which it is trained: the mistakes, the openings, the positions from the
/// repertoires, the traps, and the puzzles. Of each kind, that which has been waiting the longest comes first, but the
/// puzzles of a set are in the order that the user has chosen.
///
/// What cannot be trained is not there, so a number on a page is that of the exercises that follow it.
final dueProvider = Provider<List<Due>>((ref) {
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
    for (final review in state.due(TrainingKind.mistake))
      if (analysed.contains(review.gameId)) DueMistake(review),
    for (final review in state.due(TrainingKind.opening)) DueOpening(review),
    for (final review in state.due(TrainingKind.repertoire)) ?positions[review.item],
    for (final review in state.due(TrainingKind.trap))
      if (traps[review.item] case final trap?) DueTrap(trap),
    for (final set in ref.watch(spacedProvider))
      for (final puzzle in set.dueOn(state.today)) DuePuzzle(set, puzzle),
  ]);
});

/// How many are trained at a time. More is no longer training.
const maxAtOnce = 20;
