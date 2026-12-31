import 'package:rooklab/training/puzzle_sets.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';

/// How many of the puzzles that came back were still known.
typedef Recall = ({int known, int count});

/// How long the breaks were that are put together, in days. The last one has no end.
typedef BreakRange = ({int from, int? to});

/// What the answers of a set say about how it goes.
final class SpacedStatistics {
  SpacedStatistics(this._set, {required this._today});

  final SpacedSet _set;
  final DateTime _today;

  /// How many days [recent] looks back, with today.
  static const recentDays = 30;

  /// With fewer answers, chance decides.
  static const enough = 20;

  /// With fewer puzzles about a theme, one of them alone would decide.
  static const enoughOfTheme = 3;

  static const breaks = <BreakRange>[
    (from: 0, to: 1),
    (from: 2, to: 7),
    (from: 8, to: 21),
    (from: 22, to: 90),
    (from: 91, to: null),
  ];

  late final List<SpacedReview> _reviews = [for (final it in _set.puzzles) ...it.reviews];

  static Recall _recallOf(Iterable<SpacedReview> reviews) =>
      (known: reviews.where((it) => it.isSolved).length, count: reviews.length);

  /// How many come back on each of the next seven days. What has been waiting counts for today.
  late final List<({DateTime day, int count})> weekAhead = () {
    final days = [for (var day = 0; day < DateTime.daysPerWeek; day++) dayAfter(_today, day)];
    final counts = List.filled(days.length, 0);
    for (final puzzle in _set.puzzles) {
      if (puzzle.dueOn case final due?) {
        final away = daysBetween(_today, due);
        if (away < days.length) counts[away < 0 ? 0 : away]++;
      }
    }
    return [for (final (index, day) in days.indexed) (day: day, count: counts[index])];
  }();

  /// How it went in the last days. First answers say nothing about remembering, so they are not in it.
  late final Recall recent = _recallOf(
    _reviews.where((it) => daysBetween(it.at, _today) < recentDays),
  );

  /// How it went after breaks of different lengths, without those that never were.
  late final List<({BreakRange range, Recall recall})> byBreak = [
    for (final range in breaks)
      if (_recallOf(
            _reviews.where((it) => it.elapsed >= range.from && it.elapsed <= (range.to ?? 1 << 31)),
          )
          case final recall when recall.count > 0)
        (range: range, recall: recall),
  ];

  /// How many puzzles the user did on each day.
  late final Map<DateTime, int> byDay = () {
    final days = <DateTime, int>{};
    for (final puzzle in _set.puzzles) {
      for (final row in puzzle.log) {
        if (row.event.isAnswer) days.update(dayOf(row.at), (it) => it + 1, ifAbsent: () => 1);
      }
    }
    return days;
  }();

  /// How it goes with each theme, those that go worst first.
  late final List<ThemeResult> byTheme = [
    for (final result in resultsByTheme([
      for (final puzzle in _set.puzzles)
        for (final row in puzzle.log)
          if (row.event.isAnswer) (puzzle: puzzle.puzzle, isSolved: row.event.isSolved),
    ]))
      if (result.count >= enoughOfTheme) result,
  ];

  /// The puzzles that are forgotten again and again, the worst first.
  late final List<SpacedPuzzle> slipping = sortedBy([
    for (final puzzle in _set.puzzles)
      if (puzzle.isSlipping) puzzle,
  ], (it) => -it.slips);
}
