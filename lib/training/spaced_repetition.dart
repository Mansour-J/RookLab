import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/memory.dart';
import 'package:rooklab/training/puzzle_sets.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';

/// Whether the next puzzle comes by itself after one that was solved.
final spacedGoesOnProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.spacedByItself,
    choices: const {'on': true, 'off': false},
    // When a puzzle comes back is worth reading.
    fallback: false,
  ),
);

/// Whether the clock can be seen. It counts in any case.
final spacedClockProvider = SettingProvider<bool>(
  () =>
      Setting(PreferenceKey.spacedClock, choices: const {'on': true, 'off': false}, fallback: true),
);

/// How far the user is with a puzzle.
enum SpacedStage { fresh, learning, known, mastered }

/// An answer to a puzzle that the user had seen before, and how many days after the last time.
typedef SpacedReview = ({Puzzle puzzle, DateTime at, bool isSolved, int elapsed});

/// A puzzle of a set, and all that follows from what happened to it.
final class SpacedPuzzle {
  factory SpacedPuzzle(Puzzle puzzle, List<SpacedLogRow> log, SpacedPlan plan) {
    Memory? memory;
    SpacedLogRow? last;
    var (slips, answers, isPaused) = (0, 0, false);
    final reviews = <SpacedReview>[];
    for (final row in log) {
      switch (row.event) {
        case SpacedEvent.paused:
          isPaused = true;
        case SpacedEvent.resumed:
          isPaused = false;
          slips = 0;
        case SpacedEvent.restarted:
          isPaused = false;
          slips = answers = 0;
          memory = last = null;
        case final answer:
          if (memory == null) {
            memory = Memory.first(answer);
          } else {
            final elapsed = math.max(0, daysBetween(last!.at, row.at));
            // Somebody who has not known it since the last time cannot forget it again.
            if (!answer.isSolved && last.event.isSolved) slips++;
            memory = memory.after(answer, elapsed: elapsed);
            reviews.add((puzzle: puzzle, at: row.at, isSolved: answer.isSolved, elapsed: elapsed));
          }
          answers++;
          last = row;
      }
    }
    return SpacedPuzzle._(
      puzzle,
      List.unmodifiable(log),
      plan,
      memory: memory,
      last: last,
      slips: slips,
      answers: answers,
      isPaused: isPaused,
      reviews: List.unmodifiable(reviews),
    );
  }

  SpacedPuzzle._(
    this.puzzle,
    this.log,
    this._plan, {
    required this.memory,
    required this.last,
    required this.slips,
    required this.answers,
    required this._isPaused,
    required this.reviews,
  });

  final Puzzle puzzle;

  /// All that happened to it, the oldest first.
  final List<SpacedLogRow> log;

  final SpacedPlan _plan;

  /// Null as long as it is new.
  final Memory? memory;

  /// The last answer. Null as long as it is new.
  final SpacedLogRow? last;

  /// How often the user has forgotten it.
  final int slips;

  /// How often it was there since it was new.
  final int answers;

  final bool _isPaused;

  /// Also those before it was begun again.
  final List<SpacedReview> reviews;

  /// Whether it is forgotten again and again.
  bool get isSlipping => slips >= _plan.slips;

  /// Whether it does not come back until the user wants it to.
  bool get isLeftOut => _isPaused || isSlipping && _plan.leavesOut;

  /// How many days it could stay away. After a mistake it comes back sooner than that.
  late final int _length = switch (memory) {
    final memory? => math.min(memory.breakFor(_plan.recall), _plan.longest ?? _longest),
    null => 0,
  };

  /// Ten years. By then, everything is mastered.
  static const _longest = 3650;

  SpacedStage get stage => switch (_length) {
    0 => SpacedStage.fresh,
    < daysOfLearning => SpacedStage.learning,
    < daysOfMastery => SpacedStage.known,
    _ => SpacedStage.mastered,
  };

  /// The day on which it comes back. Null as long as it is new, or left out.
  late final DateTime? dueOn = switch (last) {
    final last? when !isLeftOut => _dayAfter(dayOf(last.at)),
    _ => null,
  };

  /// After how many days it comes back. Null as long as it is new, or left out.
  int? get daysAway => switch (dueOn) {
    final due? => daysBetween(last!.at, due),
    null => null,
  };

  DateTime _dayAfter(DateTime day) {
    final days = last!.event.isSolved ? _varied(_length) : 1;
    final due = dayAfter(day, days);
    if (_plan.daysOff.length >= DateTime.daysPerWeek) return due;
    // The nearest day on which the user trains, but never the same day again.
    for (final shift in const [0, 1, -1, 2, -2, 3, -3, 4, 5, 6]) {
      final other = dayAfter(due, shift);
      if (days + shift > 0 && !_plan.daysOff.contains(other.weekday)) return other;
    }
    return due;
  }

  /// Up to five per cent more or less, so that puzzles that were learned together do not stay together.
  int _varied(int days) {
    if (days < 3) return days;
    final varied = days + (days * 0.05 * (2 * _chance('$answers') - 1)).round();
    return math.min(varied, _plan.longest ?? _longest);
  }

  /// Whether the user has tried to solve it on a [day].
  bool wasDoneOn(DateTime day) => log.reversed
      .takeWhile((row) => !row.at.isBefore(day))
      .any((row) => row.event.isAnswer && dayOf(row.at) == day);

  /// How likely it is on a [day] that the user still knows it.
  double recallOn(DateTime day) => switch ((memory, last)) {
    (final memory?, final last?) => memory.recallAfter(math.max(0, daysBetween(last.at, day))),
    _ => 0,
  };

  /// A number from 0 to 1 that looks like chance, but is always the same for the same [reason], on every device. The
  /// usual hash code is not.
  double _chance(String reason) {
    var hash = 0x811c9dc5;
    for (final unit in '${puzzle.id} $reason'.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    // The last letters change only the lowest bits.
    return ((hash * 0x9e3779b1) & 0xffffffff) / 0xffffffff;
  }
}

/// The [puzzles] with the lowest [key] first. Where it is the same, they stay in their order.
List<SpacedPuzzle> sortedBy(List<SpacedPuzzle> puzzles, num Function(SpacedPuzzle) key) {
  final keys = [for (final (place, puzzle) in puzzles.indexed) (puzzle, key(puzzle), place)]
    ..sort((a, b) {
      final byKey = a.$2.compareTo(b.$2);
      return byKey != 0 ? byKey : a.$3 - b.$3;
    });
  return [for (final (puzzle, _, _) in keys) puzzle];
}

/// A set of puzzles of which each comes back when it is due.
final class SpacedSet {
  SpacedSet(this._row, this.puzzles);

  final SpacedSetRow _row;

  /// The easiest first.
  final List<SpacedPuzzle> puzzles;

  String get id => _row.id;
  String get name => _row.name;
  SpacedPlan get plan => _row.plan;
  int get size => puzzles.length;
  int get lowest => puzzles.firstOrNull?.puzzle.rating ?? 0;
  int get highest => puzzles.lastOrNull?.puzzle.rating ?? 0;

  /// Each puzzle is about at least one of them. Empty if they are mixed.
  Set<PuzzleTheme> get themes => themesOf(_row.themes);

  /// Whether the user has done anything with it.
  late final bool isBegun = puzzles.any((it) => it.log.isNotEmpty);

  /// Those that were not done yet.
  late final List<SpacedPuzzle> fresh = [
    for (final puzzle in puzzles)
      if (puzzle.stage == SpacedStage.fresh && !puzzle.isLeftOut) puzzle,
  ];

  late final List<SpacedPuzzle> leftOut = [
    for (final puzzle in puzzles)
      if (puzzle.isLeftOut) puzzle,
  ];

  /// How many puzzles there are at each stage. Those that are left out are at none.
  late final Map<SpacedStage, int> stages = {
    for (final stage in SpacedStage.values)
      stage: puzzles.where((it) => it.stage == stage && !it.isLeftOut).length,
  };

  /// How many the user would still know after some weeks.
  int get known => stages[SpacedStage.known]! + stages[SpacedStage.mastered]!;

  /// The new puzzles that may begin now, because not too many are being learned.
  late final List<SpacedPuzzle> ready = fresh
      .take(math.max(0, plan.atOnce - stages[SpacedStage.learning]!))
      .toList();

  /// What is due on a [day] or was before, in the order in which it comes.
  List<SpacedPuzzle> dueOn(DateTime day) {
    final due = [
      for (final puzzle in puzzles)
        if (puzzle.dueOn case final dueOn? when !dueOn.isAfter(day)) puzzle,
    ];
    final num Function(SpacedPuzzle) keyOf = switch (plan.order) {
      DueOrder.weakestFirst => (it) => it.recallOn(day),
      DueOrder.shuffled => (it) => it._chance('$day'),
      DueOrder.easiestFirst => (it) => it.puzzle.rating,
    };
    return sortedBy(due, keyOf);
  }

  /// What to do in one go on a [day]: what is due, and the new puzzles that belong to it. For somebody who wants [more],
  /// only new ones: first those that are [ready], and then any, however many are being learned.
  List<SpacedPuzzle> trainingOn(DateTime day, {bool more = false}) {
    final due = more ? const <SpacedPuzzle>[] : dueOn(day).take(plan.inOneGo).toList();
    final begun = switch (more) {
      false => newOn(day),
      true when ready.isNotEmpty => ready,
      true => fresh,
    }.take(plan.inOneGo - due.length).toList();
    return switch (plan.newPlace) {
      NewPlace.last => [...due, ...begun],
      NewPlace.first => [...begun, ...due],
      NewPlace.between => _between(due, begun),
    };
  }

  /// The new puzzles that belong to a [day]. Together with what is due then, and with what the user has done on it
  /// already, they are no more than one training has, or than the page says that there are on a day.
  List<SpacedPuzzle> newOn(DateTime day) {
    final others = dueOn(day).length + puzzles.where((it) => it.wasDoneOn(day)).length;
    return ready.take(math.max(0, math.max(plan.inOneGo, dailyWith(plan)) - others)).toList();
  }

  /// Spreads the shorter of the two lists evenly over the other.
  static List<SpacedPuzzle> _between(List<SpacedPuzzle> due, List<SpacedPuzzle> begun) {
    final all = <SpacedPuzzle>[];
    var (one, other) = (0, 0);
    while (one < due.length || other < begun.length) {
      // Whichever is further behind comes next.
      (one + 1) * begun.length <= (other + 1) * due.length
          ? all.add(due[one++])
          : all.add(begun[other++]);
    }
    return all;
  }

  /// The next day after [day] on which something comes back, and how many puzzles that are.
  ({DateTime day, int count})? nextAfter(DateTime day) {
    final later = [
      for (final puzzle in puzzles)
        if (puzzle.dueOn case final dueOn? when dueOn.isAfter(day)) dueOn,
    ];
    if (later.isEmpty) return null;
    final next = later.reduce((a, b) => a.isBefore(b) ? a : b);
    return (day: next, count: later.where((it) => it == next).length);
  }

  SpacedPuzzle? operator [](String puzzle) => _byName[puzzle];

  late final Map<String, SpacedPuzzle> _byName = {
    for (final puzzle in puzzles) puzzle.puzzle.id: puzzle,
  };

  SpacedSet _with(SpacedPuzzle changed) => SpacedSet(_row, [
    for (final puzzle in puzzles) puzzle.puzzle.id == changed.puzzle.id ? changed : puzzle,
  ]);
}

final spacedProvider = NotifierProvider<SpacedRepetition, List<SpacedSet>>(SpacedRepetition.new);

/// The set with this identifier, or null if there is none.
final spacedSetProvider = Provider.autoDispose.family<SpacedSet?, String>(
  (ref, id) =>
      ref.watch(spacedProvider.select((all) => all.where((it) => it.id == id).firstOrNull)),
);

/// The sets of the user, the oldest first.
class SpacedRepetition extends Notifier<List<SpacedSet>> {
  SpacedTable get _table => SpacedTable(ref.read(databaseProvider));

  DateTime get _now => ref.read(clockProvider)();

  @override
  List<SpacedSet> build() {
    ref.watch(restoredProvider);
    return List.unmodifiable(_table.readSets().map(_read));
  }

  SpacedSet _read(SpacedSetRow row) {
    final log = <String, List<SpacedLogRow>>{};
    for (final entry in _table.readLog(row.id)) {
      (log[entry.puzzle] ??= []).add(entry);
    }
    return SpacedSet(row, [
      for (final puzzle in _table.readPuzzles(row.id))
        SpacedPuzzle(Puzzle.fromRow(puzzle), log[puzzle.id] ?? const [], row.plan),
    ]);
  }

  /// Makes a set of up to [count] puzzles from the [source], and returns its identifier. Null if no puzzle fits.
  ///
  /// Those that are in no other set come first.
  Future<String?> create({
    required String name,
    required PuzzleSource source,
    required PuzzleChoice choice,
    required int count,
    required SpacedPlan plan,
    required math.Random random,
  }) async {
    final puzzles = await choosePuzzlesOfSet(ref, source, choice, count: count, random: random);
    if (puzzles.isEmpty) return null;
    final row = (id: newId(), name: name, themes: namesOf(choice.themes), plan: plan);
    _table.add(row, [for (final puzzle in puzzles) puzzle.row], now: _now);
    state = [
      ...state,
      SpacedSet(row, [for (final puzzle in puzzles) SpacedPuzzle(puzzle, const [], plan)]),
    ];
    return row.id;
  }

  void change(String id, {required String name, required SpacedPlan plan}) {
    _table.change(id, name: name, plan: plan, now: _now);
    state = [
      for (final set in state)
        set.id == id
            ? SpacedSet(
                (id: id, name: name, themes: set._row.themes, plan: plan),
                [for (final puzzle in set.puzzles) SpacedPuzzle(puzzle.puzzle, puzzle.log, plan)],
              )
            : set,
    ];
  }

  /// Remembers how a puzzle went, and returns what follows from it. Null if the set is gone.
  SpacedPuzzle? finish(String id, Puzzle puzzle, {required bool isSolved, required Duration time}) {
    final set = _find(id);
    if (set == null) return null;
    final spent = time > longestTime ? longestTime : time;
    _add(
      set,
      puzzle,
      answerOf(set.plan, isSolved: isSolved, time: spent),
      time: spent,
    );
    // It is one more thing done today.
    ref.read(trainingProvider.notifier).refresh();
    return _find(id)?[puzzle.id];
  }

  /// Leaves a puzzle out, takes it in again, or lets it begin anew. Returns how to take that back.
  void Function() note(String id, Puzzle puzzle, SpacedEvent event) {
    final set = _find(id);
    if (set == null) return () {};
    final row = _add(set, puzzle, event);
    return () {
      _table.removeEvent(id, row);
      ref.invalidateSelf();
    };
  }

  SpacedSet? _find(String id) => state.where((it) => it.id == id).firstOrNull;

  SpacedLogRow _add(
    SpacedSet set,
    Puzzle puzzle,
    SpacedEvent event, {
    Duration time = Duration.zero,
  }) {
    final row = (puzzle: puzzle.id, event: event, time: time, at: _now);
    _table.addEvent(set.id, row);
    final changed = SpacedPuzzle(puzzle, [...?set[puzzle.id]?.log, row], set.plan);
    state = [for (final other in state) other.id == set.id ? other._with(changed) : other];
    return row;
  }

  /// Returns how to bring it back.
  void Function() delete(String id) {
    final restore = _table.delete(id, now: _now);
    ref.invalidateSelf();
    return () {
      restore();
      ref.invalidateSelf();
    };
  }
}
