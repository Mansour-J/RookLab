import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/memory.dart';

void main() {
  const plan = SpacedPlan();
  const second = Duration(seconds: 1);

  group('a memory', () {
    test('lasts for longer the better the first answer was', () {
      final days = [
        for (final answer in [
          SpacedEvent.missed,
          SpacedEvent.slow,
          SpacedEvent.solved,
          SpacedEvent.quick,
        ])
          Memory.first(answer).days,
      ];
      expect(days, [0.5, 1.5, 3, 6]);
    });

    test('is at nine of ten when its days are over, and falls from there', () {
      final memory = Memory.first(SpacedEvent.solved);
      expect(memory.recallAfter(0), 1);
      expect(memory.recallAfter(3), closeTo(0.9, 1e-9));
      expect(memory.recallAfter(6), closeTo(0.81, 1e-9));
    });

    test('comes back when as much is left as was asked for', () {
      final memory = Memory.first(SpacedEvent.quick);
      expect(memory.breakFor(90), 6);
      expect(memory.breakFor(85), 9);
      expect(memory.breakFor(80), 13);
      expect(memory.recallAfter(9), closeTo(0.85, 0.01));
      // Even what is nearly gone does not come back on the same day.
      expect(Memory.first(SpacedEvent.missed).breakFor(97), 1);
    });

    test('grows with each answer, and less the longer it lasts already', () {
      expect(breaksWith(plan, 5), [5, 15, 37, 80, 159]);
      final shares = <double>[];
      var memory = Memory.first(SpacedEvent.solved);
      for (var i = 0; i < 6; i++) {
        final next = memory.after(SpacedEvent.solved, elapsed: memory.breakFor(85));
        shares.add(next.days / memory.days);
        memory = next;
      }
      for (var i = 1; i < shares.length; i++) {
        expect(shares[i], lessThan(shares[i - 1]));
      }
      expect(shares.last, greaterThan(1.5));
    });

    test('grows more for something that was nearly forgotten', () {
      final memory = Memory.first(SpacedEvent.solved);
      double after(int elapsed) => memory.after(SpacedEvent.solved, elapsed: elapsed).days;
      // On the same day, it has proved nothing.
      expect(after(0), 3);
      expect(after(1), lessThan(after(3)));
      expect(after(3), lessThan(after(10)));
    });

    test('grows more for something easy', () {
      final memory = Memory.first(SpacedEvent.solved);
      double after(SpacedEvent answer) => memory.after(answer, elapsed: 5).days;
      expect(after(SpacedEvent.quick), greaterThan(after(SpacedEvent.solved)));
      expect(after(SpacedEvent.solved), greaterThan(after(SpacedEvent.slow)));
      expect(after(SpacedEvent.slow), greaterThan(3));
    });

    test('is not gone after a mistake', () {
      var memory = Memory.first(SpacedEvent.solved);
      while (memory.days < 100) {
        memory = memory.after(SpacedEvent.solved, elapsed: memory.breakFor(85));
      }
      final after = memory.after(SpacedEvent.missed, elapsed: 100);
      expect(after.days, closeTo(0.4 * memory.days, 1e-9));
      expect(after.difficulty, memory.difficulty + 1.2);
      // But one that hardly lasts cannot get better by that.
      final weak = Memory.first(SpacedEvent.missed).after(SpacedEvent.missed, elapsed: 1);
      expect(weak.days, 0.5);
    });

    test('stays between easy and hard', () {
      var (easy, hard) = (Memory.first(SpacedEvent.quick), Memory.first(SpacedEvent.missed));
      for (var i = 0; i < 20; i++) {
        easy = easy.after(SpacedEvent.quick, elapsed: 5);
        hard = hard.after(SpacedEvent.missed, elapsed: 1);
      }
      expect((easy.difficulty, hard.difficulty), (1, 10));
    });
  });

  test('the time says how well something was known', () {
    SpacedEvent answer(int seconds, {bool isSolved = true, SpacedPlan plan = const SpacedPlan()}) =>
        answerOf(plan, isSolved: isSolved, time: second * seconds);
    expect(answer(3), SpacedEvent.quick);
    expect(answer(10), SpacedEvent.quick);
    expect(answer(11), SpacedEvent.solved);
    expect(answer(60), SpacedEvent.solved);
    expect(answer(61), SpacedEvent.slow);
    expect(answer(3, isSolved: false), SpacedEvent.missed);
    expect(answer(900), SpacedEvent.slow);
    final strict = plan.change(limit: (30,), quick: 3);
    expect(answer(4, plan: strict), SpacedEvent.solved);
    expect(answer(31, plan: strict), SpacedEvent.missed);
  });

  test('says about how much there is to do on a day', () {
    // Each is there three times in 20 days.
    expect(dailyWith(plan), 8);
    expect(dailyWith(plan.change(atOnce: 100)), 15);
    expect(dailyWith(plan.change(atOnce: 10)), 2);
    expect(dailyWith(plan.change(recall: 92)), greaterThan(dailyWith(plan)));
    expect(breaksWith(plan.change(longest: (30,)), 4), [5, 15, 30, 30]);
  });

  test('learns as many at the same time as there is to do on a day', () {
    // Whoever changes nothing gets what is usual.
    expect(withDaily(plan, 8), plan);
    expect(withDaily(plan, 15).atOnce, 100);
    // With more to remember, each comes back sooner, so there is room for fewer.
    expect(withDaily(plan.change(recall: 92), 8).atOnce, lessThan(plan.atOnce));
    for (var daily = 2; daily <= 30; daily++) {
      expect(dailyWith(withDaily(plan, daily)), daily);
    }
  });

  test('has the limits that there are for learning at the same time', () {
    final (:least, :most) = dailyLimits(plan);
    expect((least, most), (2, 30));
    expect(withDaily(plan, least).atOnce, 10);
    expect(withDaily(plan, most).atOnce, 200);
    expect(withDaily(plan, 500).atOnce, 200);
  });
}
