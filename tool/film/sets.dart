// The sets of puzzles that the hero of the films has, and what has happened to them.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/woodpecker.dart';

import '../../test/support/app.dart';
import '../../test/support/spaced.dart';
import '../../test/support/woodpecker.dart';
import 'crew.dart';

/// Some real puzzles, the easiest first.
Future<List<Puzzle>> _choose(
  WidgetTester tester, {
  required Set<PuzzleTheme> themes,
  required (int, int) ratings,
  required int count,
  required math.Random random,
}) async {
  final all = await tester.runAsync(() => tester.app.read(puzzlesProvider.future));
  final (lowest, highest) = ratings;
  final fitting = [
    for (final puzzle in all!)
      if (puzzle.rating >= lowest &&
          puzzle.rating <= highest &&
          (themes.isEmpty || puzzle.themes.any(themes.contains)))
        puzzle,
  ]..shuffle(random);
  return fitting.take(count).toList()..sort((a, b) => a.rating.compareTo(b.rating));
}

/// A set for Woodpecker in its sixth cycle, with [left] puzzles still to do. Each cycle went faster than the one
/// before it, as it does for people who keep to it.
Future<String> keepWoodpecker(WidgetTester tester, {int left = 12, int cycles = 6}) async {
  final random = math.Random(4);
  final puzzles = await _choose(
    tester,
    themes: const {},
    ratings: (1200, 1600),
    count: 50,
    random: random,
  );
  final hard = [for (final _ in puzzles) random.nextDouble()];
  final id = addSet(
    database,
    puzzles,
    name: 'Everyday tactics',
    now: filmTime.subtract(const Duration(hours: 1)),
    cycles: [
      for (var cycle = 0; cycle < cycles; cycle++)
        [
          for (final (index, _) in puzzles.indexed)
            if (cycle == cycles - 1 && index >= puzzles.length - left)
              null
            else
              () {
                final mean = 44 * math.pow(0.62, cycle) + 2.4;
                final time = mean * (0.5 + hard[index]) * (0.75 + 0.5 * random.nextDouble());
                final isMissed =
                    random.nextDouble() < 0.34 * math.pow(0.6, cycle) * (0.3 + 1.5 * hard[index]);
                return isMissed ? -time : time;
              }(),
        ],
    ],
  );
  tester.app.invalidate(woodpeckerProvider);
  await tester.pumpAndSettle();
  return id;
}

/// A set for spaced repetition that somebody has lived with for [days] days. What they remember follows the same rules
/// as in lib/training, so that the page of the set shows what it would show them.
Future<String> keepSpaced(WidgetTester tester, {int days = 120, int count = 150}) async {
  final random = math.Random(7);
  const themes = {PuzzleTheme.fork, PuzzleTheme.pin, PuzzleTheme.skewer};
  final puzzles = await _choose(
    tester,
    themes: themes,
    ratings: (1200, 1600),
    count: count,
    random: random,
  );
  final log = <String, List<Happened>>{};
  // How many days each one stays known for 9 of 10 people, and when it comes back.
  final stays = <String, double>{};
  final due = <String, int>{};
  final weak = {
    for (final puzzle in puzzles)
      if (random.nextDouble() < 0.04) puzzle.id,
  };
  for (var ago = days; ago >= 0; ago--) {
    if (ago > 0 && ago < days && random.nextDouble() < 0.12) continue;
    // Today is still to be done.
    if (ago == 0) break;
    final waiting = [
      for (final puzzle in puzzles)
        if (due[puzzle.id] case final day? when day >= ago) puzzle,
    ];
    final learning = stays.values.where((it) => it * 1.5 < 21).length;
    final fresh = puzzles
        .where((it) => !stays.containsKey(it.id))
        .take(math.max(0, math.min(6, 40 - learning)));
    for (final Puzzle(:id) in [...waiting.take(30), ...fresh]) {
      final before = stays[id];
      final away = before == null ? 0 : log[id]!.last.$1 - ago;
      var chance = before == null ? 0.72 : math.pow(0.9, away / before).toDouble();
      if (weak.contains(id)) chance *= 0.55;
      final seconds = 8 + random.nextInt(before == null ? 50 : 22);
      final isKnown = random.nextDouble() < chance;
      log.putIfAbsent(id, () => []).add((
        ago,
        isKnown ? (seconds <= 10 ? SpacedEvent.quick : SpacedEvent.solved) : SpacedEvent.missed,
        seconds: seconds,
      ));
      final after = stays[id] = switch (before) {
        null => isKnown ? 3 : 0.5,
        final before when isKnown => before * 2.4,
        final before => math.max(0.5, before * 0.4),
      };
      due[id] = ago - (isKnown ? math.max(1, (after * 1.54).round()) : 1);
    }
  }
  final id = addSpacedSet(
    database,
    puzzles,
    name: 'Forks, pins and skewers',
    themes: themes,
    plan: const SpacedPlan(slips: 5),
    log: log,
    now: filmTime.subtract(const Duration(hours: 1)),
  );
  tester.app.invalidate(spacedProvider);
  await tester.pumpAndSettle();
  return id;
}
