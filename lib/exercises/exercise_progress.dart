import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/share_bar.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// How far somebody is in a training that has an end.
@immutable
final class ExerciseProgress {
  const ExerciseProgress({
    required this.title,
    required this.number,
    required this.count,
    required this.results,
    this.again = 0,
    this.numberAgain,
    this.later = 0,
  });

  /// What the exercises are a part of, such as "Today".
  final String title;

  /// Which one it is, beginning with 1.
  final int number;

  /// How many there are, without those that come once more.
  final int count;

  /// Whether each of them was right, in the order in which they came. The current one is there once it is answered.
  final List<bool> results;

  /// How many come once more after that.
  final int again;

  /// Which one of those it is, beginning with 1. Null before they begin.
  final int? numberAgain;

  /// How many there are for another training after this one.
  final int later;

  /// The place of the current one among all, with those that come once more.
  int get _place => numberAgain == null ? number : count + numberAgain!;

  bool get isAnswered => results.length >= _place;

  /// Whether there is nothing left to do.
  bool get isOver => results.length >= count + again;

  /// The part that is behind when the current one is.
  double get value => number / count;

  /// Such as "1 of 20, and 1 again". What comes once more is counted apart, so that the end stays where it is.
  String label(AppLocalizations l10n) => switch (numberAgain) {
    final numberAgain? => l10n.onceMoreNumber(numberAgain, again),
    null when again > 0 => l10n.numberAndAgain(number, count, again),
    null => l10n.exerciseNumber(number, count),
  };

  /// How it went so far. Null if there is nothing to say.
  String? summary(AppLocalizations l10n) {
    final once = results.take(count);
    final found = once.where((it) => it).length;
    final missed = once.length - found;
    final parts = [
      if (found > 0) l10n.foundCount(found),
      if (missed > 0) l10n.missedCount(missed),
      if (later > 0) l10n.moreLater(later),
    ];
    return parts.isEmpty ? null : parts.join(', ');
  }
}

/// Shows an [ExerciseProgress] where there is space to spare: a mark for each exercise, and how it went.
class ExerciseProgressPanel extends StatelessWidget {
  const ExerciseProgressPanel(this.progress, {super.key});

  final ExerciseProgress progress;

  /// With more than this, the marks would be too small to tell one from the other.
  static const _maxMarks = 40;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final label = progress.label(l10n);
    final summary = progress.summary(l10n);
    return Semantics(
      container: true,
      label: ['${progress.title}: $label', ?summary].join('. '),
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text(progress.title, style: theme.textTheme.titleSmall)),
              const SizedBox(width: 12),
              Text(label, style: faint),
            ],
          ),
          const SizedBox(height: 8),
          _marks(theme.colorScheme),
          const SizedBox(height: 6),
          // Also as long as there is nothing to say, so that nothing moves with the first answer.
          Text(summary ?? '', style: faint),
        ],
      ),
    );
  }

  Widget _marks(ColorScheme colors) {
    final ExerciseProgress(:results, :count, :again) = progress;
    final all = count + again;
    final now = progress.isAnswered ? 0 : 1;
    final toCome = all - results.length - now;
    if (all > _maxMarks) {
      final found = results.where((it) => it).length;
      return ShareBar([
        (count: found, color: colors.goodMove),
        (count: results.length - found, color: colors.inaccuracy),
        (count: now, color: colors.primary),
        (count: toCome, color: colors.surfaceContainerHighest),
      ], height: 6);
    }
    return Row(
      spacing: all > 25 ? 2 : 4,
      children: [
        for (var i = 0; i < all; i++)
          Expanded(
            child: Container(
              height: 6,
              decoration: BoxDecoration(
                color: switch (results.elementAtOrNull(i)) {
                  true => colors.goodMove,
                  false => colors.inaccuracy,
                  null when i == progress._place - 1 => colors.primary,
                  null => colors.surfaceContainerHighest,
                },
                borderRadius: const BorderRadius.all(Radius.circular(3)),
              ),
            ),
          ),
      ],
    );
  }
}
