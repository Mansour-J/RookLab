import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/puzzle_sets.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/woodpecker.dart';
import 'package:sqlite3/sqlite3.dart';

/// How a puzzle went in a cycle: the seconds that it took, negative if it was missed. Null if it was not done.
typedef Went = num?;

/// Writes a set with these [puzzles] into the [database], and how they went in each of the [cycles]. The last cycle
/// was at the time [now], each other one a week before the next. Returns the identifier of the set.
String addSet(
  Database database,
  List<Puzzle> puzzles, {
  String name = 'Forks',
  Set<PuzzleTheme> themes = const {},
  WoodpeckerPlan plan = usualPlan,
  List<List<Went>> cycles = const [],
  required DateTime now,
  String? id,
}) {
  final table = WoodpeckerTable(database);
  final setId = id ?? newId();
  table.add(
    (
      id: setId,
      name: name,
      themes: namesOf(themes),
      plan: plan,
      size: puzzles.length,
      lowest: 0,
      highest: 0,
    ),
    [for (final puzzle in puzzles) puzzle.row],
    now: now,
  );
  for (final (index, results) in cycles.indexed) {
    final at = now.subtract(Duration(days: 7 * (cycles.length - 1 - index)));
    for (final (place, went) in results.indexed) {
      if (went == null) continue;
      table.addAttempt(
        setId,
        (
          cycle: index + 1,
          puzzle: puzzles[place].id,
          isSolved: went >= 0,
          time: Duration(milliseconds: (went.abs() * 1000).round()),
        ),
        startedAt: at,
        now: at,
      );
    }
  }
  return setId;
}
