import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/puzzle_sets.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:sqlite3/sqlite3.dart';

/// Something that happened to a puzzle so many days ago, and how many seconds it took.
typedef Happened = (int daysAgo, SpacedEvent event, {int seconds});

/// Short names for what happens most often.
Happened knew(int daysAgo, {int seconds = 20}) => (daysAgo, SpacedEvent.solved, seconds: seconds);
Happened missed(int daysAgo, {int seconds = 20}) => (daysAgo, SpacedEvent.missed, seconds: seconds);

/// Writes a set with these [puzzles] into the [database], and what happened to each of them, the oldest first. Returns
/// the identifier of the set.
String addSpacedSet(
  Database database,
  List<Puzzle> puzzles, {
  String name = 'Forks',
  Set<PuzzleTheme> themes = const {},
  SpacedPlan plan = const SpacedPlan(),
  Map<String, List<Happened>> log = const {},
  required DateTime now,
  String? id,
}) {
  final table = SpacedTable(database);
  final setId = id ?? newId();
  table.add(
    (id: setId, name: name, themes: namesOf(themes), plan: plan),
    [for (final puzzle in puzzles) puzzle.row],
    now: now,
  );
  for (final MapEntry(key: puzzle, value: all) in log.entries) {
    for (final (daysAgo, event, :seconds) in all) {
      table.addEvent(setId, (
        puzzle: puzzle,
        event: event,
        time: Duration(seconds: seconds),
        at: DateTime(now.year, now.month, now.day - daysAgo, now.hour, now.minute),
      ));
    }
  }
  return setId;
}
