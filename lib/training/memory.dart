import 'dart:math' as math;

import 'package:rooklab/storage/spaced_table.dart';

/// How well somebody remembers something.
///
/// It is forgotten quickly at first, and then more and more slowly. Each time that it is known again, it stays for
/// longer. The numbers are close to those of FSRS, a public model that was fitted to the reviews of many learners.
final class Memory {
  const Memory._(this.days, this.difficulty);

  /// After the first [answer].
  factory Memory.first(SpacedEvent answer) => Memory._(switch (answer) {
    SpacedEvent.quick => 6,
    SpacedEvent.solved => 3,
    SpacedEvent.slow => 1.5,
    _ => _least,
  }, _difficultyAfter(5, answer));

  /// How long it lasts: after so many days, nine of ten things like this are still known.
  final double days;

  /// How hard it is to keep, from 1 to 10.
  final double difficulty;

  /// Even what was missed is not gone at once.
  static const _least = 0.5;

  /// How it is after another [answer], so many days after the last one.
  Memory after(SpacedEvent answer, {required int elapsed}) {
    final difficulty = _difficultyAfter(this.difficulty, answer);
    if (!answer.isSolved) return Memory._(math.min(days, math.max(_least, 0.4 * days)), difficulty);
    // It grows more for something easy, and less the longer it lasts already.
    final forEase = (11 - difficulty) / 10;
    final forLength = math.pow(math.max(days, _least) / 3, -0.29);
    // Knowing something that was nearly forgotten helps the most. At nine of ten, this is 1.
    final forRisk = _risk(recallAfter(elapsed)) / _risk(0.9);
    return Memory._(days * (1 + 1.86 * forEase * forLength * forRisk), difficulty);
  }

  static double _risk(double recall) => math.exp(2.61 * (1 - recall)) - 1;

  static double _difficultyAfter(double difficulty, SpacedEvent answer) =>
      (difficulty +
              switch (answer) {
                SpacedEvent.quick => -0.8,
                SpacedEvent.solved => -0.3,
                SpacedEvent.slow => 0.4,
                _ => 1.2,
              })
          .clamp(1, 10);

  /// How likely it is to be known after so many days, from 0 to 1.
  double recallAfter(int elapsed) => math.pow(0.9, elapsed / days).toDouble();

  /// After how many days it should come back, so that [recall] of 100 are still known then.
  int breakFor(int recall) => math.max(1, (days * math.log(recall / 100) / math.log(0.9)).round());
}

/// What the time and the result say about how well the user knew it.
SpacedEvent answerOf(SpacedPlan plan, {required bool isSolved, required Duration time}) {
  Duration seconds(int count) => Duration(seconds: count);
  return switch (null) {
    _ when !isSolved => SpacedEvent.missed,
    _ when plan.limit != null && time > seconds(plan.limit!) => SpacedEvent.missed,
    _ when time <= seconds(plan.quick) => SpacedEvent.quick,
    _ when time > seconds(plan.slow) => SpacedEvent.slow,
    _ => SpacedEvent.solved,
  };
}

/// What comes back within so many days is still being learned.
const daysOfLearning = 21;

/// What stays for so many days is mastered.
const daysOfMastery = 90;

/// The first breaks of something that is always known, in days.
List<int> breaksWith(SpacedPlan plan, int count) {
  final breaks = <int>[];
  var memory = Memory.first(SpacedEvent.solved);
  while (breaks.length < count) {
    final days = memory.breakFor(plan.recall);
    breaks.add(math.min(days, plan.longest ?? days));
    memory = memory.after(SpacedEvent.solved, elapsed: breaks.last);
  }
  return breaks;
}

/// About how many puzzles there are to do on a day, as long as so many are being learned as the [plan] allows.
int dailyWith(SpacedPlan plan) {
  // Each is there once as something new, and then after each short break.
  final breaks = breaksWith(plan, 10).takeWhile((days) => days < daysOfLearning);
  return math.max(1, (plan.atOnce * (1 + breaks.length) / breaks.fold(0, (a, b) => a + b)).round());
}

/// How many puzzles can be learned at the same time.
const _fewestAtOnce = 10;
const _mostAtOnce = 200;

/// The [plan] with about so many puzzles to do on a day. How many are learned at the same time follows from that.
SpacedPlan withDaily(SpacedPlan plan, int daily) {
  var nearest = plan.change(atOnce: _fewestAtOnce);
  for (var atOnce = _fewestAtOnce; atOnce <= _mostAtOnce; atOnce += 5) {
    final other = plan.change(atOnce: atOnce);
    if ((dailyWith(other) - daily).abs() < (dailyWith(nearest) - daily).abs()) nearest = other;
  }
  return nearest;
}

/// Between how many and how many puzzles there can be on a day by [withDaily].
({int least, int most}) dailyLimits(SpacedPlan plan) =>
    (least: dailyWith(withDaily(plan, 0)), most: dailyWith(withDaily(plan, 1000)));
