import 'dart:async';

import 'package:dartchess/dartchess.dart' show Move;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/features/training/run_result.dart';
import 'package:rooklab/features/training/streak_controller.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';
import 'package:rooklab/training/runs.dart';
import 'package:rooklab/training/streak.dart';

/// Puzzle Streak: ever harder puzzles until the first wrong move.
class StreakScreen extends ConsumerStatefulWidget {
  const StreakScreen({super.key});

  @override
  ConsumerState<StreakScreen> createState() => _StreakScreenState();
}

class _StreakScreenState extends ConsumerState<StreakScreen> {
  /// Long enough to see the own move arrive, before the other side answers or the next puzzle comes.
  static const _pause = Duration(milliseconds: 500);

  Timer? _timer;

  /// After a wrong move the board stays, until the user has seen what was wrong.
  bool _showsResult = false;

  StreakController get _controller => ref.read(streakProvider.notifier);

  @override
  void initState() {
    super.initState();
    if (_controller.isLeft) unawaited(Future.microtask(() => _controller.again()));
    _goOnSoon(ref.read(streakProvider).run);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _goOnSoon(StreakRun? run) {
    if (run == null || run.end != null) return;
    final next = switch (run.exercise) {
      final exercise when exercise.isAnswerDue => () => _controller.reply(),
      final exercise when exercise.isDone => () => unawaited(_controller.next()),
      _ => null,
    };
    if (next == null) return;
    _timer?.cancel();
    _timer = Timer(_pause, next);
  }

  /// A run that is not over waits for the user. The Training screen says so.
  void _close() {
    _controller.isLeft = ref.read(streakProvider).run?.end != null;
    context.go('/training');
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(streakProvider, (_, state) => _goOnSoon(state.run));
    final l10n = AppLocalizations.of(context);
    final (:run, :isLoading) = ref.watch(streakProvider);
    // This takes a moment the first time.
    if (isLoading || _controller.isLeft) return const Scaffold();
    if (run == null) {
      return TrainingPage(
        title: l10n.streak,
        child: TrainingMessage(l10n.noPuzzlesForRun, icon: Icons.error_outline),
      );
    }
    if (run.end == RunEnd.outOfPuzzles || run.end != null && _showsResult) {
      return _result(l10n, run);
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final exercise = run.exercise;
    final wrong = exercise.wrong?.moves.last;
    final solution = wrong == null ? null : exercise.solution;
    final hasMoved = exercise.game.moves.any((move) => move.side == exercise.side);
    final best = _controller.bestBefore;
    final (icon, color, text) = switch (null) {
      _ when wrong != null => (Icons.cancel, colors.blunder, l10n.streakOver(run.score)),
      _ when exercise.isDone => (Icons.star, colors.goodMove, l10n.exerciseSolved),
      _ when hasMoved => (Icons.check_circle, colors.goodMove, l10n.goOn),
      _ => (null, null, l10n.puzzleQuestion(exercise.side.name)),
    };
    String? explain(String Function(MoveNode move) write) =>
        wrong == null ? null : l10n.wrongMoveInRun(write(wrong), write(solution!));

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: ExerciseLayout(
        // Another board for every puzzle. Otherwise the pieces would wander from one to the next.
        key: ObjectKey(run.puzzle),
        title: l10n.streak,
        subtitle: l10n.streakIntro,
        action: _Score(run.score),
        closeLabel: l10n.stopTraining,
        onClose: _close,
        game: exercise.shown,
        orientation: exercise.side,
        onMove: exercise.isUsersTurn ? (Move move) => _controller.attempt(move) : null,
        helpButton: run.end == null
            ? HelpButton(
                run.hasSkipped ? l10n.skipUsed : l10n.skipMove,
                icon: Icons.skip_next,
                onPressed: run.canSkip ? () => _controller.skip() : null,
                // Not after the last move, because it would skip one of a puzzle that nobody has seen yet.
                isPaused: !run.canSkip && !run.hasSkipped && !exercise.isDone,
              )
            : null,
        mainButton: run.end == null
            ? null
            : (label: l10n.seeResult, onPressed: () => setState(() => _showsResult = true)),
        question: [
          ExerciseMessage(
            icon: icon,
            color: color,
            text: text,
            detail: explain((move) => move.numberedFigurine),
            semanticLabel: wrong == null ? null : '$text. ${explain((move) => move.inWords(l10n))}',
          ),
          const SizedBox(height: 4),
          Text(
            [l10n.ratingIs(run.puzzle.rating), if (best != null) l10n.yourBest(best)].join(' · '),
            style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
          ),
          if (run.moves == 0 && !run.hasSkipped) ...[
            const SizedBox(height: 4),
            Text(
              l10n.explainSkip,
              style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }

  Widget _result(AppLocalizations l10n, StreakRun run) => RunResult(
    title: l10n.streak,
    reason: run.end == RunEnd.outOfPuzzles ? l10n.outOfPuzzles : l10n.wrongMoveEndsStreak,
    score: run.score,
    bestBefore: _controller.bestBefore,
    numbers: [
      if (run.highest > 0) (l10n.highestSolved, '${run.highest}'),
      (l10n.movesPlayed, '${run.moves}'),
      (l10n.skipLabel, run.hasSkipped ? l10n.skipWasUsed : l10n.skipWasNotUsed),
    ],
    toReview: [
      if (run.end == RunEnd.mistake)
        (puzzle: run.puzzle, isSolved: false, reason: l10n.endedStreak),
    ],
    againLabel: l10n.newStreak,
    onAgain: () {
      setState(() => _showsResult = false);
      _controller.again();
    },
    onClose: _close,
  );
}

/// How many puzzles were solved in a row.
class _Score extends StatelessWidget {
  const _Score(this.score);

  final int score;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = theme.colorScheme.primary;
    return Semantics(
      label: AppLocalizations.of(context).spokenScore(score),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.local_fire_department, color: color),
            const SizedBox(width: 4),
            Text('$score', style: theme.textTheme.headlineSmall?.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}
