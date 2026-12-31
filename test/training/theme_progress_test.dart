import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/theme_progress.dart';
import 'package:rooklab/training/training.dart';

import '../support/puzzles.dart';

/// So many puzzles about a [theme], of which so many were [solved].
List<({Iterable<PuzzleTheme> themes, bool isSolved})> _tries(
  PuzzleTheme theme,
  int solved,
  int count,
) => [
  for (var i = 0; i < count; i++) (themes: [theme], isSolved: i < solved),
];

void main() {
  test('says what is weak, what is strong, and what was hardly tried', () {
    final progress = ThemeProgress([
      ..._tries(PuzzleTheme.fork, 6, 6),
      ..._tries(PuzzleTheme.pin, 9, 9),
      ..._tries(PuzzleTheme.skewer, 1, 5),
      ..._tries(PuzzleTheme.sacrifice, 2, 6),
      ..._tries(PuzzleTheme.endgame, 3, 6),
      ..._tries(PuzzleTheme.opening, 4, 6),
      ..._tries(PuzzleTheme.promotion, 0, 4),
      ..._tries(PuzzleTheme.quietMove, 1, 1),
    ]);
    expect(progress.weakest.map((it) => it.theme), [
      PuzzleTheme.skewer,
      PuzzleTheme.sacrifice,
      PuzzleTheme.endgame,
    ]);
    // Of two that are as good, that with more tries.
    expect(progress.strongest, [PuzzleTheme.pin, PuzzleTheme.fork, PuzzleTheme.opening]);
    expect(progress.tried, hasLength(6));
    expect(progress.tried.first.theme, PuzzleTheme.skewer);
    expect(progress.hardlyTried.take(2).map((it) => (it.theme, it.count)), [
      (PuzzleTheme.promotion, 4),
      (PuzzleTheme.quietMove, 1),
    ]);
    expect(progress.hardlyTried.skip(2).map((it) => it.count), everyElement(0));
    expect(progress.tried.length + progress.hardlyTried.length, PuzzleTheme.values.length);
  });

  test('nothing is worth practising that always goes well, and nothing is both', () {
    final all = ThemeProgress([
      ..._tries(PuzzleTheme.fork, 5, 5),
      ..._tries(PuzzleTheme.pin, 3, 5),
    ]);
    expect(all.weakest.map((it) => it.theme), [PuzzleTheme.pin]);
    expect(all.strongest, [PuzzleTheme.fork]);
    // Nothing goes well just because there is nothing better.
    final weak = ThemeProgress([
      ..._tries(PuzzleTheme.fork, 5, 9),
      for (final theme in PuzzleTheme.values.take(4)) ..._tries(theme, 1, 5),
    ]);
    expect(weak.strongest, [PuzzleTheme.fork]);
    expect(ThemeProgress(const []).tried, isEmpty);
  });

  test('is about the puzzles with a rating, whatever is stored about them', () async {
    final database = openTemporaryDatabase();
    final container = ProviderContainer(
      overrides: [
        databaseProvider.overrideWithValue(database),
        puzzlesProvider.overrideWith((ref) async => [longPuzzle('old')]),
      ],
    );
    addTearDown(database.close);
    addTearDown(container.dispose);
    container.listen(themeProgressProvider, (_, _) {});
    Map<PuzzleTheme, int> counts() => {
      for (final it in container.read(themeProgressProvider).hardlyTried)
        if (it.count > 0) it.theme: it.count,
    };
    container.read(trainingProvider.notifier).finishPuzzle(shortPuzzle('new'), isSolved: true);
    expect(counts(), {PuzzleTheme.mateIn1: 1});
    // Before the themes were stored, only the puzzles that came with the app were there.
    TrainingTable(database).addAttempt((
      kind: TrainingKind.puzzle,
      item: 'old',
      isSolved: false,
      rating: 990,
      doneAt: DateTime.now(),
    ), id: 'old');
    container.read(trainingProvider.notifier).refresh();
    await container.read(puzzlesProvider.future);
    expect(counts(), {PuzzleTheme.mateIn1: 1, PuzzleTheme.mateIn2: 1});
  });
}
