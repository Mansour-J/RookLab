import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/in_front.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/features/training/thinking_time.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/spaced_repetition.dart';

/// Lets the user solve a puzzle of a set, remembers how it went, and says when it comes back.
///
/// Give it another key for another puzzle.
class SpacedExercise extends ConsumerStatefulWidget {
  const SpacedExercise({
    super.key,
    required this.set,
    required this.puzzle,
    this.subtitle,
    required this.progress,
    this.isOnceMore = false,
    this.comesOnceMore = false,
    required this.onFinished,
    this.onLeftOut,
    required this.nextLabel,
    required this.onNext,
    required this.onClose,
  });

  final SpacedSet set;
  final SpacedPuzzle puzzle;
  final String? subtitle;
  final ExerciseProgress progress;

  /// Whether it was missed a moment ago. Then this is only to try it again, and nothing is remembered.
  final bool isOnceMore;

  /// Whether it comes once more in this training if it is missed.
  final bool comesOnceMore;

  /// Called once, with the puzzle as it is now, and whether the user knew it.
  final void Function(SpacedPuzzle after, {required bool isKnown}) onFinished;

  /// Called if the user leaves it out after that.
  final ValueChanged<SpacedPuzzle>? onLeftOut;

  final String nextLabel;
  final VoidCallback onNext;
  final VoidCallback onClose;

  @override
  ConsumerState<SpacedExercise> createState() => _SpacedExerciseState();
}

class _SpacedExerciseState extends ConsumerState<SpacedExercise> with ThinkingTime {
  /// The exercise is made once, because the view begins again with another one.
  late final _exercise = widget.puzzle.puzzle.start();

  /// What follows from the answer. Null until it is solved or missed.
  SpacedPuzzle? _after;

  /// Whether a hint is all that went wrong.
  bool _isMissedByHint = false;

  /// Leads to the next puzzle by itself, if the user wants that.
  Timer? _goingOn;

  /// Long enough to see that the last move was right, and when the puzzle comes back.
  static const _pause = Duration(milliseconds: 1800);

  @override
  void dispose() {
    _goingOn?.cancel();
    super.dispose();
  }

  void _onChanged(Exercise exercise) {
    // It counts now, and not when the user goes on: whoever leaves here has missed it all the same.
    if (_after == null && (exercise.hasFailed || exercise.hasHelp)) {
      _isMissedByHint = !exercise.hasFailed;
      _finish(isSolved: false);
    }
    // Not while the other side moves.
    think(isThinking: exercise.isUsersTurn && _after == null);
  }

  void _finish({required bool isSolved}) {
    if (_after != null) return;
    think(isThinking: false);
    final SpacedExercise(:set, :puzzle, :isOnceMore) = widget;
    final after = isOnceMore
        ? puzzle
        : ref
              .read(spacedProvider.notifier)
              .finish(set.id, puzzle.puzzle, isSolved: isSolved, time: spent);
    // The set can only be gone if it was deleted in the meantime.
    if (after == null) return;
    setState(() => _after = after);
    if (!isOnceMore) {
      ref.read(countProvider)(Event.spacedPuzzle(isSolved: isSolved, rating: puzzle.puzzle.rating));
    }
    // What takes too long counts as missed.
    widget.onFinished(after, isKnown: isOnceMore ? isSolved : after.last!.event.isSolved);
  }

  void _onFinished(ExerciseOutcome outcome) {
    _finish(isSolved: outcome.isSolved);
    // After a hint, there is something to look at.
    if (outcome.isSolved && ref.read(spacedGoesOnProvider)) {
      _goingOn = Timer(_pause, () {
        if (InFront.of(context)) _next();
      });
    }
  }

  void _next() {
    _goingOn?.cancel();
    widget.onNext();
  }

  void _leaveOut(SpacedPuzzle after) {
    ref.read(spacedProvider.notifier).note(widget.set.id, after.puzzle, SpacedEvent.paused);
    final now = ref.read(spacedSetProvider(widget.set.id))?[after.puzzle.id];
    if (now == null) return;
    setState(() => _after = now);
    widget.onLeftOut?.call(now);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final puzzle = widget.puzzle.puzzle;
    final after = _after;
    return ExerciseView(
      exercise: _exercise,
      title: widget.set.name,
      subtitle: widget.subtitle,
      progress: widget.progress,
      // What the header says about the number gets longer after a mistake. So it is on the line below the name, whether
      // there is a clock or not.
      action: ref.watch(spacedClockProvider) ? PuzzleClock(watch) : const SizedBox.shrink(),
      question: l10n.puzzleQuestion(_exercise.side.name),
      seenText: l10n.puzzleSeen,
      helpedText: l10n.solvedWithHintOnce,
      hintCost: widget.isOnceMore ? null : l10n.countsAsMissed,
      aboutOf: (exercise) => [
        if (after == null)
          Text(_before(l10n), style: faint)
        else ...[
          if (_isMissedByHint && !widget.isOnceMore)
            Text(
              l10n.missedByHint,
              style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
            ),
          Text(_whenItComes(l10n, after)),
          if (_howItWent(l10n, after) case final text?) Text(text, style: faint),
        ],
      ],
      detailsOf: (exercise) => [
        if (after != null && after.isSlipping && !after.isLeftOut) ...[
          Text(l10n.keepsSlipping(after.slips), style: faint),
          ExerciseLink(l10n.leaveOut, onPressed: () => _leaveOut(after)),
        ],
        // Not before, because it would help too much.
        if (exercise.isDone)
          Text(
            l10n.puzzleWas(
              puzzle.rating,
              [
                for (final theme in PuzzleTheme.values)
                  if (puzzle.themes.contains(theme)) theme.label(l10n),
              ].join(', '),
            ),
            style: faint,
          ),
      ],
      onChanged: _onChanged,
      onFinished: _onFinished,
      nextLabel: widget.nextLabel,
      onNext: _next,
      onClose: widget.onClose,
    );
  }

  /// What the user should know before the first move.
  String _before(AppLocalizations l10n) {
    if (widget.isOnceMore) return l10n.onceMoreIntro;
    final SpacedPuzzle(:last, :answers) = widget.puzzle;
    return last == null
        ? l10n.isNewPuzzle
        : l10n.seenBefore(answers, last.event.isSolved ? 'known' : 'missed');
  }

  String _whenItComes(AppLocalizations l10n, SpacedPuzzle after) {
    final days = after.daysAway;
    if (days == null) return after.isSlipping ? l10n.nowLeftOut(after.slips) : l10n.isLeftOut;
    final when = whenInWords(l10n, days);
    return !after.last!.event.isSolved && widget.comesOnceMore && !widget.isOnceMore
        ? l10n.comesBackToday(when)
        : l10n.comesBack(when);
  }

  /// What the time has to do with it. Nothing if the puzzle was missed on the board.
  String? _howItWent(AppLocalizations l10n, SpacedPuzzle after) {
    if (widget.isOnceMore) return null;
    final (:event, time: spent, puzzle: _, at: _) = after.last!;
    final time = spent.inWords(l10n);
    final limit = widget.set.plan.limit;
    return switch (event) {
      SpacedEvent.quick => l10n.solvedQuickly(time),
      SpacedEvent.slow => l10n.solvedSlowly(time),
      SpacedEvent.solved => l10n.solvedIn(time),
      _ when limit != null && spent > Duration(seconds: limit) => l10n.solvedTooLate(
        time,
        Duration(seconds: limit).inWholeWords(l10n),
      ),
      _ => null,
    };
  }
}
