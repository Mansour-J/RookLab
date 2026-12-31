import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart' as time;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/in_front.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/training/training_page.dart';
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

class _WoodpeckerTrainScreenState extends ConsumerState<WoodpeckerTrainScreen> {
  late final int _cycle;
  late final DateTime _startedAt;
  late final SetHistory _history;

  /// What is left of the cycle, with the current puzzle at the front.
  late List<Puzzle> _left;

  late int _solved;
  late int _missed;

  /// Null until it is solved or missed.
  _Result? _result;

  /// How long the user has thought about the current puzzle.
  final Stopwatch _watch = time.clock.stopwatch();

  /// Whether it is up to the user, so that the time counts.
  bool _isThinking = false;

  /// Whether the user has turned to something else, so that it does not.
  bool _isAway = false;

  late final AppLifecycleListener _lifecycle;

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
    _lifecycle = AppLifecycleListener(
      onInactive: () => _setAway(isAway: true),
      onResume: () => _setAway(isAway: false),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateWatch();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _goingOn?.cancel();
    super.dispose();
  }

  void _setAway({required bool isAway}) {
    _isAway = isAway;
    _updateWatch();
  }

  /// Lets the time run only while the user can see the puzzle, and think about it.
  void _updateWatch() =>
      _isThinking && !_isAway && InFront.of(context) ? _watch.start() : _watch.stop();

  void _onChanged(Exercise exercise) {
    // The other side has made its first move, or its answer.
    if (exercise.isUsersTurn) _isThinking = _result == null;
    // It counts now, and not when the user goes on: whoever leaves here has missed it all the same.
    if (exercise.hasFailed) _finish(isSolved: false);
    _updateWatch();
  }

  void _finish({required bool isSolved}) {
    if (_result != null) return;
    _isThinking = false;
    _updateWatch();
    final puzzle = _left.first;
    final spent = _watch.elapsed > longestTime ? longestTime : _watch.elapsed;
    ref
        .read(woodpeckerProvider.notifier)
        .finish(
          widget.id,
          puzzle,
          cycle: _cycle,
          isSolved: isSolved,
          time: spent,
          startedAt: _startedAt,
        );
    final count = ref.read(countProvider);
    count(Event.woodpeckerPuzzle(isSolved: isSolved, rating: puzzle.rating));
    if (_left.length == 1) count(Event.cycleFinish(_cycle));
    setState(() {
      _result = (isSolved: isSolved, time: spent);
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
    _watch
      ..stop()
      ..reset();
    setState(() {
      _left = _left.sublist(1);
      _result = null;
      _isThinking = false;
    });
  }

  void _close() => context.go(setLocation(widget.id));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final set = ref.watch(woodpeckerSetProvider(widget.id));
    if (set == null || _left.isEmpty) {
      return TrainingPage(
        title: l10n.woodpecker,
        onBack: () => context.go(setsLocation),
        backLabel: l10n.backToSets,
        child: TrainingMessage(l10n.setGone, icon: Icons.error_outline),
      );
    }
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
      action: showsTime ? _Clock(_watch) : null,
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
        else if (result == null)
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

/// The time for the current puzzle. Follows it without rebuilding the whole page.
class _Clock extends StatefulWidget {
  const _Clock(this.watch);

  final Stopwatch watch;

  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  late final Timer _timer;
  int _seconds = 0;

  @override
  void initState() {
    super.initState();
    _seconds = widget.watch.elapsed.inSeconds;
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) {
      final seconds = widget.watch.elapsed.inSeconds;
      if (seconds != _seconds) setState(() => _seconds = seconds);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final seconds = math.min(_seconds, longestTime.inSeconds);
    return Semantics(
      label: '${l10n.spokenClock}: ${Duration(seconds: seconds).inWords(l10n)}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(end: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.timer_outlined, size: 20, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 6),
            Text(
              '${seconds ~/ 60}:${'${seconds % 60}'.padLeft(2, '0')}',
              style: theme.textTheme.titleLarge?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
