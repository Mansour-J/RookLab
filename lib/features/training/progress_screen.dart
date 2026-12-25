import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';

/// What the user has done, and how it went over time.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  /// More than this says nothing about today, and does not fit.
  static const _maxPoints = 200;

  static List<double> _latest(List<double> values) =>
      values.sublist(math.max(0, values.length - _maxPoints));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(trainingProvider);
    final accuracies = [
      // The list has the latest first.
      for (final game in ref.watch(gameLibraryProvider).reversed)
        if (game.userSide case final side?)
          ?(side.name == 'white' ? game.whiteAccuracy : game.blackAccuracy),
    ];
    if (state.attempts.isEmpty && accuracies.isEmpty) {
      return TrainingPage(
        title: l10n.progressTitle,
        child: TrainingMessage(l10n.noProgressYet, icon: Icons.show_chart),
      );
    }

    final puzzles = state.puzzles;
    final solved = puzzles.where((puzzle) => puzzle.isSolved).length;
    final known = [
      (l10n.yourMistakes, TrainingKind.mistake),
      (l10n.openingsTitle, TrainingKind.opening),
      (l10n.trapsTitle, TrainingKind.trap),
    ];
    return TrainingPage(
      title: l10n.progressTitle,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          _Row(l10n.doneToday, '${state.doneToday}'),
          _Row(l10n.daysInARow, '${state.daysInARow}'),
          _Row(l10n.solvedPuzzles, l10n.solvedOf(solved, puzzles.length)),
          if (puzzles.isNotEmpty) ...[
            _Title(l10n.puzzleRatingLabel, value: '${state.puzzleRating}'),
            _LineChart(
              _latest([
                initialPuzzleRating.toDouble(),
                for (final puzzle in puzzles) puzzle.rating!.toDouble(),
              ]),
              description: l10n.ratingChartDescription,
              minRange: 200,
            ),
          ],
          if (accuracies.length > 1) ...[
            _Title(
              l10n.gamesAccuracy,
              value: l10n.accuracyOf(
                (accuracies.reduce((a, b) => a + b) / accuracies.length).round().toString(),
              ),
            ),
            _LineChart(
              _latest(accuracies),
              description: l10n.accuracyChartDescription,
              minRange: 20,
              max: 100,
            ),
          ],
          if (known.any((it) => state.reviews(it.$2).isNotEmpty)) ...[
            _Title(l10n.knownItems),
            for (final (label, kind) in known)
              if (state.reviews(kind).length case final count when count > 0)
                _Row(label, l10n.knownOf(state.known(kind), count)),
          ],
          if (puzzles.isNotEmpty) ...[_Title(l10n.byTheme), _Themes(puzzles)],
          if (puzzles.isNotEmpty || accuracies.length > 1)
            Padding(
              padding: const EdgeInsets.only(top: 16),
              child: Text(
                l10n.oldestFirst,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text, {this.value});

  final String text;
  final String? value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
    child: Row(
      children: [
        Expanded(child: Text(text, style: Theme.of(context).textTheme.titleSmall)),
        if (value case final value?) Text(value, style: Theme.of(context).textTheme.titleLarge),
      ],
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(child: Text(label)),
          const SizedBox(width: 16),
          Text(value, style: Theme.of(context).textTheme.titleSmall),
        ],
      ),
    ),
  );
}

/// How often the user solved puzzles of each theme, those that went worst first.
class _Themes extends ConsumerWidget {
  const _Themes(this.attempts);

  final List<AttemptRow> attempts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final puzzles = {
      for (final puzzle in ref.watch(puzzlesProvider).value ?? const <Puzzle>[]) puzzle.id: puzzle,
    };
    final counts = <PuzzleTheme, ({int solved, int count})>{};
    for (final attempt in attempts) {
      for (final theme in puzzles[attempt.item]?.themes ?? const <PuzzleTheme>{}) {
        final (:solved, :count) = counts[theme] ?? (solved: 0, count: 0);
        counts[theme] = (solved: solved + (attempt.isSolved ? 1 : 0), count: count + 1);
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) {
        final byShare = (a.value.solved / a.value.count).compareTo(b.value.solved / b.value.count);
        return byShare != 0 ? byShare : b.value.count.compareTo(a.value.count);
      });
    return Column(
      children: [
        for (final MapEntry(key: theme, value: (:solved, :count)) in sorted)
          _Row(theme.label(l10n), l10n.solvedOf(solved, count)),
      ],
    );
  }
}

/// Values over time, with the lowest and the highest next to them.
class _LineChart extends StatelessWidget {
  const _LineChart(this.values, {required this.description, required this.minRange, this.max});

  final List<double> values;
  final String description;

  /// Smaller differences than this should not look like much.
  final double minRange;

  /// The highest value there can be.
  final double? max;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final lowest = values.reduce(math.min);
    final highest = values.reduce(math.max);
    final missing = math.max(0, minRange - (highest - lowest)) / 2;
    var top = highest + missing;
    var bottom = lowest - missing;
    if (max case final max? when top > max) {
      bottom -= top - max;
      top = max;
    }
    return Semantics(
      label: description,
      child: SizedBox(
        height: 140,
        child: Row(
          children: [
            Expanded(
              child: CustomPaint(
                size: Size.infinite,
                painter: _LinePainter(
                  values,
                  top: top,
                  bottom: bottom,
                  line: theme.colorScheme.primary,
                  grid: theme.colorScheme.outlineVariant,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('${top.round()}', style: faint),
                Text('${bottom.round()}', style: faint),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(
    this.values, {
    required this.top,
    required this.bottom,
    required this.line,
    required this.grid,
  });

  final List<double> values;
  final double top;
  final double bottom;
  final Color line;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()..color = grid;
    for (final y in [0.5, size.height / 2, size.height - 0.5]) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }
    Offset point(int index) => Offset(
      values.length == 1 ? size.width / 2 : 4 + (size.width - 8) * index / (values.length - 1),
      size.height * (top - values[index]) / (top - bottom),
    );
    final path = Path()..moveTo(point(0).dx, point(0).dy);
    for (var i = 1; i < values.length; i++) {
      path.lineTo(point(i).dx, point(i).dy);
    }
    canvas
      ..drawPath(
        path,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawCircle(point(values.length - 1), 4, Paint()..color = line);
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.values != values || old.line != line || old.grid != grid;
}
