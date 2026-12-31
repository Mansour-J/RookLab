import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/in_front.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/set_options_screen.dart';
import 'package:rooklab/features/training/thinking_time.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

/// Goes on with the cycle that the user is in, or begins the next one.
class WoodpeckerTrainScreen extends ConsumerStatefulWidget {
  const WoodpeckerTrainScreen(this.id, {super.key});

  /// That of the set.
  final String id;

  @override
  ConsumerState<WoodpeckerTrainScreen> createState() => _WoodpeckerTrainScreenState();
}

/// How the current puzzle went. What comes next does not follow from this, so the board stays as it is.
typedef _Result = ({bool isSolved, Duration time});

class _WoodpeckerTrainScreenState extends ConsumerState<WoodpeckerTrainScreen> with ThinkingTime {
  late final int _cycle;
  late final DateTime _startedAt;
  late final SetHistory _history;

  /// What is left of the cycle, with the current puzzle at the front.
  late List<Puzzle> _left;

  late int _solved;
  late int _missed;

  /// Null until it is solved or missed.
  _Result? _result;

  /// Leads to the next puzzle by itself, if the user wants that.
  Timer? _goingOn;

  /// Long enough to see that the last move was right, and how fast.
  static const _pause = Duration(milliseconds: 1200);

  @override
  void initState() {
    super.initState();
    final set = ref.read(woodpeckerSetProvider(widget.id));
    _history = ref.read(setHistoryProvider(widget.id));
    _cycle = set?.currentNumber ?? 1;
    _startedAt = ref.read(clockProvider)();
    _left = _history.left(_cycle, order: set?.plan.order ?? CycleOrder.same, id: widget.id);
    _solved = set?.open?.solved ?? 0;
    _missed = set?.open?.missed ?? 0;
  }

  @override
  void dispose() {
    _goingOn?.cancel();
    super.dispose();
  }

  void _onChanged(Exercise exercise) {
    // It counts now, and not when the user goes on: whoever leaves here has missed it all the same.
    if (exercise.hasFailed || exercise.hasHelp) _finish(isSolved: false);
    // Not while the other side moves.
    think(isThinking: exercise.isUsersTurn && _result == null);
  }

  void _finish({required bool isSolved}) {
    if (_result != null) return;
    think(isThinking: false);
    final puzzle = _left.first;
    final time = spent;
    ref
        .read(woodpeckerProvider.notifier)
        .finish(
          widget.id,
          puzzle,
          cycle: _cycle,
          isSolved: isSolved,
          time: time,
          startedAt: _startedAt,
        );
    final count = ref.read(countProvider);
    count(Event.woodpeckerPuzzle(isSolved: isSolved, rating: puzzle.rating));
    if (_left.length == 1) count(Event.cycleFinish(_cycle));
    setState(() {
      _result = (isSolved: isSolved, time: time);
      isSolved ? _solved++ : _missed++;
    });
  }

  void _onFinished(ExerciseOutcome outcome) {
    _finish(isSolved: outcome.isSolved);
    // After a hint, there is something to look at.
    if (outcome.isSolved && ref.read(woodpeckerGoesOnProvider)) {
      _goingOn = Timer(_pause, () {
        if (InFront.of(context)) _next();
      });
    }
  }

  void _next() {
    _goingOn?.cancel();
    if (_left.length == 1) return _close();
    resetTime();
    setState(() {
      _left = _left.sublist(1);
      _result = null;
    });
  }

  void _close() => context.go(setLocation(widget.id));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final set = ref.watch(woodpeckerSetProvider(widget.id));
    if (set == null || _left.isEmpty) return const WoodpeckerSetGone();
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final puzzle = _left.first;
    final exercise = puzzle.start();
    final showsTime = ref.watch(woodpeckerClockProvider);
    final before = _history.before(_cycle, puzzle);
    final result = _result;
    return ExerciseView(
      key: ObjectKey(puzzle),
      exercise: exercise,
      title: set.name,
      subtitle: l10n.cycleAndPuzzle(_cycle, set.size - _left.length + 1, set.size),
      action: showsTime ? PuzzleClock(watch) : null,
      question: l10n.puzzleQuestion(exercise.side.name),
      seenText: l10n.missedInCycle,
      helpedText: l10n.hintInCycle,
      detailsOf: (exercise) => [
        const SizedBox(height: 12),
        if (showsTime && result != null)
          Text(_comparison(l10n, result, before), style: theme.textTheme.titleSmall)
        else if (showsTime && before != null)
          Text(
            before.isSolved
                ? l10n.lastTimeWas(before.time.inWords(l10n))
                : l10n.lastTimeMissed(before.time.inWords(l10n)),
            style: faint,
          )
        else if (_solved + _missed == 0)
          Text(l10n.woodpeckerRules, style: faint),
        if (_solved + _missed > 0) Text(l10n.solvedAndMissed(_solved, _missed), style: faint),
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
      nextLabel: _left.length == 1 ? l10n.seeCycle : l10n.nextPuzzle,
      onNext: _next,
      onClose: _close,
    );
  }

  /// How long the puzzle took, and what that is compared with the last time. If one of the two was missed, that would
  /// compare nothing.
  String _comparison(AppLocalizations l10n, _Result result, CycleAttemptRow? before) {
    final spent = result.time.inWords(l10n);
    if (before == null || !before.isSolved || !result.isSolved) return l10n.tookTime(spent);
    final difference = result.time - before.time;
    if (difference.inMilliseconds.abs() < 100) return l10n.tookTime(spent);
    return difference.isNegative
        ? l10n.fasterThanLast(spent, (-difference).inWords(l10n))
        : l10n.slowerThanLast(spent, difference.inWords(l10n));
  }
}
