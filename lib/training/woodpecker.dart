import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';

/// How a set is trained unless the user wants something else.
const WoodpeckerPlan usualPlan = (cycles: 7, goal: 50, breakDays: 1, order: CycleOrder.same);

/// How many puzzles a set can have.
const setSizes = [25, 50, 100, 200, 500, 1000];

/// Nobody thinks about a puzzle for longer. Whoever was away must not spoil the average.
const longestTime = Duration(minutes: 15);

/// Whether the next puzzle of a set comes by itself after one that was solved.
final woodpeckerGoesOnProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.woodpeckerByItself,
    choices: const {'on': true, 'off': false},
    // Unlike other puzzles, these are about speed.
    fallback: true,
  ),
);

/// Whether the clock can be seen, and how long a puzzle took in the cycle before.
final woodpeckerClockProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.woodpeckerClock,
    choices: const {'on': true, 'off': false},
    fallback: true,
  ),
);

/// Once through a set, or on the way.
final class Cycle {
  Cycle(this._row, {required int size, this.before})
    : isOver = _row.isEnded || _row.solved + _row.missed >= size;

  final CycleRow _row;

  /// The one before this, if there is one.
  final Cycle? before;

  /// Whether there is nothing left to do in it.
  final bool isOver;

  int get number => _row.number;
  int get solved => _row.solved;
  int get missed => _row.missed;
  int get done => solved + missed;

  /// How long all puzzles took together.
  Duration get time => _row.time;

  DateTime get startedAt => _row.startedAt;

  /// When its last puzzle was done.
  DateTime get lastAt => _row.lastAt;

  /// The part of the puzzles that was solved, from 0 to 1.
  double get accuracy => solved / done;

  /// How long a puzzle took on average, whether it was solved or missed.
  Duration get average => time ~/ done;

  /// How long a puzzle should take in this cycle by the [plan]. Null if nobody can say.
  Duration? goalOf(WoodpeckerPlan plan) => switch ((before, plan.goal)) {
    (final before?, final goal?) => before.average * (goal / 100),
    _ => null,
  };
}

/// What there is to do with a set.
enum SetStage {
  /// No puzzle was done yet.
  fresh,

  /// The user is in the middle of a cycle.
  open,

  /// It is better to wait with the next cycle.
  resting,

  /// The next cycle can begin.
  ready,

  /// All cycles of the plan are done.
  through,
}

/// A set of puzzles that the user solves again and again.
final class WoodpeckerSet {
  const WoodpeckerSet._(this._row, this.cycles);

  final WoodpeckerSetRow _row;

  /// The first one first. Only the last can be not over.
  final List<Cycle> cycles;

  String get id => _row.id;
  String get name => _row.name;
  int get size => _row.size;
  int get lowest => _row.lowest;
  int get highest => _row.highest;
  WoodpeckerPlan get plan => _row.plan;

  /// Null if the puzzles are mixed.
  PuzzleTheme? get theme => PuzzleTheme.values.asNameMap()[_row.theme];

  /// The cycle that the user is in.
  Cycle? get open => switch (cycles.lastOrNull) {
    final last? when !last.isOver => last,
    _ => null,
  };

  List<Cycle> get finished => [
    for (final cycle in cycles)
      if (cycle.isOver) cycle,
  ];

  /// The cycle that the user is in, or that comes next.
  int get currentNumber => open?.number ?? (cycles.lastOrNull?.number ?? 0) + 1;

  /// The day on which the next cycle should begin. Null while there is one, or before the first.
  DateTime? get nextOn => switch (cycles.lastOrNull) {
    final last? when last.isOver => dayAfter(dayOf(last.lastAt), plan.breakDays),
    _ => null,
  };

  SetStage stageOn(DateTime day) => switch (null) {
    _ when cycles.isEmpty => SetStage.fresh,
    _ when open != null => SetStage.open,
    _ when finished.length >= plan.cycles => SetStage.through,
    _ when day.isBefore(nextOn!) => SetStage.resting,
    _ => SetStage.ready,
  };
}

/// How a puzzle went in each cycle, the first one first.
typedef PuzzleHistory = ({Puzzle puzzle, List<CycleAttemptRow> attempts});

/// How the same puzzles went in two cycles.
typedef Comparison = ({
  int count,
  int solved,
  Duration time,
  int solvedBefore,
  Duration timeBefore,
});

/// The puzzles of a set in their order, and how they went.
final class SetHistory {
  SetHistory(this.puzzles, this.attempts);

  final List<Puzzle> puzzles;

  /// The first cycle comes first.
  final List<CycleAttemptRow> attempts;

  late final Map<String, List<CycleAttemptRow>> _byPuzzle = () {
    final all = <String, List<CycleAttemptRow>>{};
    for (final attempt in attempts) {
      (all[attempt.puzzle] ??= []).add(attempt);
    }
    return all;
  }();

  List<CycleAttemptRow> attemptsAt(Puzzle puzzle) => _byPuzzle[puzzle.id] ?? const [];

  /// How [puzzle] went the last time before the cycle with this [number].
  CycleAttemptRow? before(int number, Puzzle puzzle) =>
      attemptsAt(puzzle).where((it) => it.cycle < number).lastOrNull;

  /// What is still to be done in the cycle with this [number] of the set called [id], in the order in which it comes.
  List<Puzzle> left(int number, {required CycleOrder order, required String id}) {
    final done = {
      for (final attempt in attempts)
        if (attempt.cycle == number) attempt.puzzle,
    };
    final all = switch (order) {
      CycleOrder.same => puzzles,
      // Always the same for the same cycle, so that it can go on after the app was closed. An identifier has 32 digits.
      CycleOrder.shuffled => [
        ...puzzles,
      ]..shuffle(math.Random(int.parse(id.substring(0, 6), radix: 16) + number)),
      CycleOrder.hardestFirst => _hardestFirst(number),
    };
    return [
      for (final puzzle in all)
        if (!done.contains(puzzle.id)) puzzle,
    ];
  }

  List<Puzzle> _hardestFirst(int number) {
    final last = {for (final puzzle in puzzles) puzzle: before(number, puzzle)};
    final places = {for (final (place, puzzle) in puzzles.indexed) puzzle: place};
    int rank(CycleAttemptRow? attempt) => attempt?.isSolved ?? false ? 1 : 0;
    return [...puzzles]..sort((a, b) {
      final (one, other) = (last[a], last[b]);
      if (rank(one) != rank(other)) return rank(one) - rank(other);
      final byTime = (other?.time ?? Duration.zero).compareTo(one?.time ?? Duration.zero);
      return byTime != 0 ? byTime : places[a]! - places[b]!;
    });
  }

  /// The puzzles that do not get better: first those that were missed the last time, the most often missed at the front.
  /// Then those that took longer than [average] the last time, and at least as long as the first time.
  List<PuzzleHistory> stubborn({required Duration average}) {
    final missed = <PuzzleHistory>[];
    final slow = <PuzzleHistory>[];
    for (final puzzle in puzzles) {
      final all = attemptsAt(puzzle);
      if (all.isEmpty) continue;
      if (!all.last.isSolved) {
        missed.add((puzzle: puzzle, attempts: all));
      } else if (all.length > 1 && all.last.time > average && all.last.time >= all.first.time) {
        slow.add((puzzle: puzzle, attempts: all));
      }
    }
    int misses(PuzzleHistory it) => it.attempts.where((attempt) => !attempt.isSolved).length;
    Duration longer(PuzzleHistory it) => it.attempts.last.time - it.attempts.first.time;
    return [
      ...missed..sort((a, b) {
        final byMisses = misses(b) - misses(a);
        return byMisses != 0 ? byMisses : b.attempts.last.time.compareTo(a.attempts.last.time);
      }),
      ...slow..sort((a, b) => longer(b).compareTo(longer(a))),
    ];
  }

  /// How the puzzles about each theme went in the cycle with this [number], those that went worst first.
  List<({PuzzleTheme theme, int solved, int count})> byTheme(int number) {
    final solved = {
      for (final attempt in attempts)
        if (attempt.cycle == number) attempt.puzzle: attempt.isSolved,
    };
    final all = [
      for (final theme in PuzzleTheme.values)
        if ([
              for (final puzzle in puzzles)
                if (puzzle.themes.contains(theme)) ?solved[puzzle.id],
            ]
            case final results when results.isNotEmpty)
          (theme: theme, solved: results.where((it) => it).length, count: results.length),
    ];
    return all..sort((a, b) {
      final byShare = (a.solved / a.count).compareTo(b.solved / b.count);
      return byShare != 0 ? byShare : b.count.compareTo(a.count);
    });
  }

  /// The cycle with this [number] and the one [before] it, by the puzzles that were done in both. Null if there are none.
  ///
  /// In the middle of a cycle, all others are still to come, and often those are the hard ones. So nobody should compare
  /// it with the whole of another.
  Comparison? compare(int number, {required int before}) {
    final earlier = {
      for (final attempt in attempts)
        if (attempt.cycle == before) attempt.puzzle: attempt,
    };
    Comparison? sum;
    for (final attempt in attempts.where((it) => it.cycle == number)) {
      final other = earlier[attempt.puzzle];
      if (other == null) continue;
      sum = (
        count: (sum?.count ?? 0) + 1,
        solved: (sum?.solved ?? 0) + (attempt.isSolved ? 1 : 0),
        time: (sum?.time ?? Duration.zero) + attempt.time,
        solvedBefore: (sum?.solvedBefore ?? 0) + (other.isSolved ? 1 : 0),
        timeBefore: (sum?.timeBefore ?? Duration.zero) + other.time,
      );
    }
    return sum;
  }

  /// How long the puzzles that are [left] in a cycle took in the one before. Null if one of them was not done then.
  Duration? timeBefore(int number, Iterable<Puzzle> left) {
    var sum = Duration.zero;
    for (final puzzle in left) {
      final attempt = attemptsAt(puzzle).where((it) => it.cycle == number - 1).firstOrNull;
      if (attempt == null) return null;
      sum += attempt.time;
    }
    return sum;
  }
}

/// Which puzzles a set is made from.
typedef PuzzleChoice = ({PuzzleTheme? theme, int lowest, int highest});

final woodpeckerProvider = NotifierProvider<Woodpecker, List<WoodpeckerSet>>(Woodpecker.new);

/// The set with this identifier, or null if there is none.
final woodpeckerSetProvider = Provider.autoDispose.family<WoodpeckerSet?, String>(
  (ref, id) =>
      ref.watch(woodpeckerProvider.select((all) => all.where((it) => it.id == id).firstOrNull)),
);

/// The puzzles never change, so they are read only once.
final _setPuzzlesProvider = Provider.autoDispose.family<List<Puzzle>, String>((ref, id) {
  // Until it is deleted, or brought back.
  ref.watch(woodpeckerSetProvider(id).select((it) => it?.size));
  return List.unmodifiable([
    for (final row in WoodpeckerTable(ref.watch(databaseProvider)).readPuzzles(id))
      Puzzle.fromRow(row),
  ]);
});

/// The puzzles of the set with this identifier, and how they went.
final setHistoryProvider = Provider.autoDispose.family<SetHistory, String>((ref, id) {
  ref.watch(woodpeckerSetProvider(id));
  return SetHistory(
    ref.watch(_setPuzzlesProvider(id)),
    WoodpeckerTable(ref.watch(databaseProvider)).readAttempts(id),
  );
});

/// The sets of the user, the oldest first.
class Woodpecker extends Notifier<List<WoodpeckerSet>> {
  WoodpeckerTable get _table => WoodpeckerTable(ref.read(databaseProvider));

  DateTime get _now => ref.read(clockProvider)();

  @override
  List<WoodpeckerSet> build() {
    ref.watch(restoredProvider);
    return _read();
  }

  List<WoodpeckerSet> _read() {
    final cycles = <String, List<CycleRow>>{};
    for (final row in _table.readCycles()) {
      (cycles[row.setId] ??= []).add(row);
    }
    return List.unmodifiable([
      for (final row in _table.readSets())
        WoodpeckerSet._(row, _cyclesOf(cycles[row.id] ?? const [], size: row.size)),
    ]);
  }

  static List<Cycle> _cyclesOf(List<CycleRow> rows, {required int size}) {
    final cycles = <Cycle>[];
    for (final row in rows) {
      cycles.add(Cycle(row, size: size, before: cycles.lastOrNull));
    }
    return List.unmodifiable(cycles);
  }

  /// Makes a set of up to [count] puzzles from the [source], and returns its identifier. Null if no puzzle fits.
  ///
  /// Those that are in no other set come first.
  Future<String?> create({
    required String name,
    required PuzzleSource source,
    required PuzzleChoice choice,
    required int count,
    required WoodpeckerPlan plan,
    required math.Random random,
  }) async {
    final (:theme, :lowest, :highest) = choice;
    final puzzles = <Puzzle>[];
    for (final except in [_table.readNames(), const <String>{}]) {
      if (puzzles.length == count) break;
      puzzles.addAll(
        await source.choose(
          lowest: lowest,
          highest: highest,
          count: count - puzzles.length,
          random: random,
          theme: theme,
          except: {...except, for (final puzzle in puzzles) puzzle.id},
        ),
      );
    }
    if (puzzles.isEmpty) return null;
    puzzles.sort((a, b) => a.rating.compareTo(b.rating));
    final id = newId();
    _table.add(
      (
        id: id,
        name: name,
        theme: theme?.name,
        plan: plan,
        size: puzzles.length,
        lowest: puzzles.first.rating,
        highest: puzzles.last.rating,
      ),
      [for (final puzzle in puzzles) puzzle.row],
      now: _now,
    );
    state = _read();
    return id;
  }

  void change(String id, {required String name, required WoodpeckerPlan plan}) {
    _table.change(id, name: name, plan: plan, now: _now);
    state = _read();
  }

  /// Remembers how a puzzle went in a cycle that began at [startedAt] or before.
  void finish(
    String id,
    Puzzle puzzle, {
    required int cycle,
    required bool isSolved,
    required Duration time,
    required DateTime startedAt,
  }) {
    _table.addAttempt(
      id,
      (
        cycle: cycle,
        puzzle: puzzle.id,
        isSolved: isSolved,
        time: time > longestTime ? longestTime : time,
      ),
      startedAt: startedAt,
      now: _now,
    );
    state = _read();
    // It is one more thing done today.
    ref.read(trainingProvider.notifier).refresh();
  }

  /// Ends the cycle that the user is in, although not all puzzles are done.
  void endCycle(WoodpeckerSet set) {
    if (set.open case final open?) _table.endCycle(set.id, open.number, now: _now);
    state = _read();
  }

  /// Returns how to bring it back.
  void Function() delete(String id) {
    final restore = _table.delete(id, now: _now);
    state = _read();
    return () {
      restore();
      state = _read();
    };
  }
}
