import 'dart:async';

import 'package:dartchess/dartchess.dart' show Move, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/features/training/run_result.dart';
import 'package:rooklab/features/training/storm_controller.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/runs.dart';
import 'package:rooklab/training/storm.dart';
import 'package:rooklab/training/training.dart';

/// Puzzle Storm: as many puzzles as possible in three minutes.
class StormScreen extends ConsumerStatefulWidget {
  const StormScreen({super.key});

  @override
  ConsumerState<StormScreen> createState() => _StormScreenState();
}

class _StormScreenState extends ConsumerState<StormScreen> {
  Timer? _reply;
  late final Timer _ticker;
  late final AppLifecycleListener _lifecycle;

  StormController get _controller => ref.read(stormProvider.notifier);

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(milliseconds: 100), (_) => _controller.tick());
    // Timers may stand still while the app is hidden. The clock does not.
    _lifecycle = AppLifecycleListener(onResume: () => _controller.tick());
    if (_controller.isLeft) unawaited(Future.microtask(() => _controller.again()));
    _replySoon(ref.read(stormProvider).run);
  }

  @override
  void dispose() {
    _reply?.cancel();
    _ticker.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _replySoon(StormRun? run) {
    if (run == null || run.end != null || !run.exercise.isAnswerDue) return;
    _reply?.cancel();
    _reply = Timer(
      run.startedAt == null ? stormFirstDelay : stormReplyDelay,
      () => _controller.reply(),
    );
  }

  void _close() {
    _controller.isLeft = true;
    context.go('/training');
  }

  /// A run that has begun ends here, and the user sees the result. The clock goes on while they decide.
  Future<void> _leave() async {
    if (!(ref.read(stormProvider).run?.isRunning ?? false)) return _close();
    final l10n = AppLocalizations.of(context);
    final isSure = await showDialog<bool>(
      context: context,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final question = ModalRoute.of(context)!;
          // When the time is up, there is nothing left to ask. The run also ends because of the answer,
          // but then this is already closing.
          ref.listen(stormProvider, (_, state) {
            if (state.run?.end != null && question.isCurrent) Navigator.pop(context, false);
          });
          return AlertDialog(
            title: Text(l10n.endRunTitle),
            content: Text(l10n.endRunText),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(l10n.keepPlaying),
              ),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.endRun)),
            ],
          );
        },
      ),
    );
    if ((isSure ?? false) && mounted) _controller.stop();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(stormProvider, (_, state) => _replySoon(state.run));
    final l10n = AppLocalizations.of(context);
    final (:run, :isLoading) = ref.watch(stormProvider);
    // This takes a moment the first time.
    if (isLoading || _controller.isLeft) return const Scaffold();
    if (run == null) {
      return TrainingPage(
        title: l10n.storm,
        child: TrainingMessage(l10n.noPuzzlesForRun, icon: Icons.error_outline),
      );
    }
    if (run.end != null) return _result(l10n, run);

    final (icon, color, text, detail) = _message(l10n, run);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) unawaited(_leave());
      },
      child: ExerciseLayout(
        // Another board for every puzzle. Otherwise the pieces would wander from one to the next.
        key: ObjectKey(run.puzzle),
        title: l10n.storm,
        subtitle: l10n.stormIntro,
        action: const _Clock(),
        closeLabel: l10n.stopTraining,
        onClose: _leave,
        game: run.exercise.shown,
        orientation: run.side,
        onMove: run.exercise.isUsersTurn ? (Move move) => _controller.attempt(move) : null,
        // Nothing to end the run by accident right under the board. Closing asks first.
        buttons: const [],
        children: [
          Row(
            children: [
              Semantics(
                label: l10n.spokenScore(run.score),
                excludeSemantics: true,
                child: Text(
                  '${run.score}',
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 20),
              Expanded(child: _Combo(run.combo)),
            ],
          ),
          const SizedBox(height: 12),
          ExerciseMessage(icon: icon, color: color, text: text, detail: detail),
        ],
      ),
    );
  }

  /// What the last move did, or what to do.
  (IconData, Color, String, String?) _message(AppLocalizations l10n, StormRun run) {
    final colors = Theme.of(context).colorScheme;
    if (run.moves == 0) {
      return (
        Icons.search,
        colors.primary,
        l10n.puzzleQuestion(run.side.name),
        run.side == Side.white ? l10n.stormStartWhite : l10n.stormStartBlack,
      );
    }
    return switch (run.clockChange) {
      final change? when change.isNegative => (
        Icons.cancel,
        colors.blunder,
        l10n.timeLost(-change.inSeconds),
        null,
      ),
      final change? => (Icons.more_time, colors.goodMove, l10n.timeWon(change.inSeconds), null),
      null => (Icons.check_circle, colors.goodMove, l10n.goOn, null),
    };
  }

  Widget _result(AppLocalizations l10n, StormRun run) => RunResult(
    title: l10n.storm,
    reason: switch (run.end!) {
      RunEnd.outOfPuzzles => l10n.outOfPuzzles,
      RunEnd.stopped => l10n.runStopped,
      RunEnd.timeUp || RunEnd.mistake => l10n.timeIsUp,
    },
    score: run.score,
    bestBefore: _controller.bestBefore,
    numbers: [
      (l10n.runAccuracy, l10n.accuracyOf('${(run.accuracy * 100).round()}')),
      if (run.highest > 0) (l10n.highestSolved, '${run.highest}'),
      (l10n.bestCombo, '${run.bestCombo}'),
      (l10n.movesPlayed, '${run.moves}'),
      (l10n.runTime, l10n.seconds('${run.time.inSeconds}')),
      (l10n.timePerPuzzle, l10n.seconds(_inSeconds(run.timePerPuzzle))),
      (l10n.averageMoveTime, l10n.seconds(_inSeconds(run.timePerMove))),
    ],
    toReview: [
      for (final (index, result) in run.results.indexed)
        if (!result.isSolved || run.isSlow(result))
          (
            puzzle: result.puzzle,
            isSolved: result.isSolved,
            reason: switch (null) {
              _ when result.isSolved => l10n.slowPuzzle(result.time.inSeconds),
              // Only the last one can be open.
              _ when index == run.results.length - 1 && run.exercise.wrong == null =>
                l10n.unfinishedPuzzle,
              _ => l10n.missedPuzzle(result.time.inSeconds),
            },
          ),
    ],
    againLabel: l10n.playAgain,
    onAgain: _controller.again,
    onClose: _close,
  );

  static String _inSeconds(Duration duration) =>
      (duration.inMilliseconds / 1000).toStringAsFixed(1);
}

/// The time that is left. Follows it without rebuilding the whole screen.
class _Clock extends ConsumerStatefulWidget {
  const _Clock();

  @override
  ConsumerState<_Clock> createState() => _ClockState();
}

class _ClockState extends ConsumerState<_Clock> {
  /// From here on the clock is red.
  static const _shortTime = 20;

  late final Timer _timer;
  late int _seconds = _secondsLeft();

  /// A second counts until it is over, so that the clock only shows zero when the time is up.
  int _secondsLeft() {
    final left = ref.read(stormProvider).run?.timeLeft(ref.read(clockProvider)());
    return ((left ?? stormTime).inMilliseconds / 1000).ceil();
  }

  void _update() {
    final seconds = _secondsLeft();
    if (seconds != _seconds) setState(() => _seconds = seconds);
  }

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => _update());
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(stormProvider, (_, _) => _update());
    final isRunning = ref.watch(stormProvider.select((state) => state.run?.isRunning ?? false));
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (background, foreground) = switch (null) {
      _ when _seconds < _shortTime => (colors.errorContainer, colors.onErrorContainer),
      _ when isRunning => (colors.primaryContainer, colors.onPrimaryContainer),
      _ => (colors.surfaceContainer, colors.onSurface),
    };
    final (minutes, seconds) = (_seconds ~/ 60, _seconds % 60);
    return Semantics(
      label: AppLocalizations.of(context).spokenTimeLeft(minutes, seconds),
      excludeSemantics: true,
      child: Container(
        margin: const EdgeInsetsDirectional.only(end: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(color: background, borderRadius: AppTheme.controlRadius),
        child: Text(
          '$minutes:${'$seconds'.padLeft(2, '0')}',
          style: theme.textTheme.titleLarge?.copyWith(
            color: foreground,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

/// How many moves in a row were right, and how far it is to the next bonus.
class _Combo extends StatelessWidget {
  const _Combo(this.combo);

  final int combo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final bonus = StormCombo.nextBonus(combo);
    return Semantics(
      label: l10n.spokenCombo(combo, bonus),
      excludeSemantics: true,
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text(l10n.combo(combo), style: theme.textTheme.titleSmall)),
              Text(
                l10n.comboBonus(bonus),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TweenAnimationBuilder(
            tween: Tween(end: StormCombo.progressOf(combo)),
            duration: Motion.of(context, Motion.standard),
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 8,
              borderRadius: const BorderRadius.all(Radius.circular(4)),
            ),
          ),
        ],
      ),
    );
  }
}
