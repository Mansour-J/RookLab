import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart' as time;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/in_front.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/puzzle_sets.dart';

/// Measures how long the user thinks about a puzzle. The time runs only while it is up to them, and while they can see
/// the puzzle.
mixin ThinkingTime<T extends StatefulWidget> on State<T> {
  final Stopwatch watch = time.clock.stopwatch();

  /// Whether it is up to the user, so that the time counts.
  bool _isThinking = false;

  /// Whether the user has turned to something else, so that it does not.
  bool _isAway = false;

  late final AppLifecycleListener _lifecycle;

  /// So long, but no longer than anybody thinks.
  Duration get spent => watch.elapsed > longestTime ? longestTime : watch.elapsed;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onInactive: () => _setAway(isAway: true),
      onResume: () => _setAway(isAway: false),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  void _setAway({required bool isAway}) {
    _isAway = isAway;
    _update();
  }

  void _update() => _isThinking && !_isAway && InFront.of(context) ? watch.start() : watch.stop();

  /// Lets the time run, or stops it.
  void think({required bool isThinking}) {
    _isThinking = isThinking;
    _update();
  }

  /// Begins at zero, for the next puzzle.
  void resetTime() {
    _isThinking = false;
    watch
      ..stop()
      ..reset();
  }
}

/// The time for the current puzzle. Follows it without rebuilding the whole page.
class PuzzleClock extends StatefulWidget {
  const PuzzleClock(this.watch, {super.key});

  final Stopwatch watch;

  @override
  State<PuzzleClock> createState() => _PuzzleClockState();
}

class _PuzzleClockState extends State<PuzzleClock> {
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
