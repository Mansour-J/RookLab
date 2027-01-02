import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/app/error_log.dart';
import 'package:rooklab/app/past_run.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/log_line.dart';
import 'package:rooklab/statistics/post_hog.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/report_storage_error.dart';

/// When the app was started. Overridden in `loadApp`.
final startedAtProvider = Provider<DateTime>((ref) => clock.now());

/// Counts when the app is in use, for how long, and which of its parts. It also writes into the log how the app is.
///
/// On a computer, its window can stay open for days while the user does something else. So what counts is
/// whether they are in it, and not whether they could see it.
class UsageWatcher extends ConsumerStatefulWidget {
  const UsageWatcher({super.key, required this.location, required this.page, required this.child});

  /// The address of the page that is open.
  final String location;

  /// That address as it is in the code, such as `/books/:id`. So it says nothing about what is on the page.
  final String page;
  final Widget child;

  /// The part of the app at this address. Null for a page that only leads to others, and for a game against
  /// the computer, which is not always there.
  static Area? areaAt(String location) => switch (Uri.parse(location).pathSegments) {
    // What is below the page about the games of the user counts as it did before it was there. That page leads to others.
    ['training', 'games'] => null,
    ['training', 'games', 'game', ...] => Area.games,
    ['training', 'games', 'finding', ...] => Area.insights,
    ['training', 'games', ...final rest] => areaAt('/training/${rest.join('/')}'),
    ['board', ...] => Area.board,
    ['games' || 'training', 'insights', 'games' || 'plays' || 'ratings', ...] => Area.games,
    ['games' || 'training', 'insights', ...] ||
    ['games', 'other', 'insights', ...] ||
    ['games', 'people', _, 'insights', ...] ||
    ['games', 'players', _, _, 'insights', ...] => Area.insights,
    ['games', _, ...] => Area.games,
    ['training', 'puzzles', ...] || ['training', 'progress', 'puzzles'] => Area.puzzles,
    ['training', 'streak', ...] => Area.streak,
    ['training', 'storm', ...] => Area.storm,
    ['training', 'woodpecker', ...] => Area.woodpecker,
    ['training', 'spaced', ...] => Area.spaced,
    ['training', 'mistakes', ...] => Area.mistakes,
    ['training', 'openings', ...] => Area.openings,
    ['training', 'traps', ...] => Area.traps,
    ['training', 'own', ...] => Area.ownPuzzles,
    ['training', 'studies', ...] => Area.studies,
    ['training', 'scan', ...] => Area.scan,
    ['books', 'document' || 'diagrams', ...] => Area.documents,
    ['books', _, _, ...] => Area.books,
    _ => null,
  };

  @override
  ConsumerState<UsageWatcher> createState() => _UsageWatcherState();
}

class _UsageWatcherState extends ConsumerState<UsageWatcher> with WidgetsBindingObserver {
  /// Whoever comes back after more than this begins another visit.
  static const _longPause = Duration(minutes: 30);

  late final Statistics _statistics;
  late final ErrorLog _errors;
  AppLifecycleListener? _listener;

  /// How long the user was in the app in this visit.
  final Stopwatch _seen = clock.stopwatch();

  /// How many of [Event.visitMarks] are behind.
  int _marks = 0;

  /// Runs until the next one.
  Timer? _nextMark;

  /// The first page takes longer than others, and the log has that already.
  bool _hasSeenFirstFrame = false;

  /// When the user turned to something else. Not a stopwatch, because that stands still while a phone sleeps.
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    if (ref.read(statisticsTargetProvider) == null) return;
    _statistics = ref.read(statisticsProvider.notifier);
    _errors = ref.read(errorLogProvider);
    _listener = AppLifecycleListener(
      onInactive: _onLeave,
      onResume: _onReturn,
      onHide: () => _statistics.note(LogLine.hide()),
      onShow: () => _statistics.note(LogLine.show()),
    );
    WidgetsBinding.instance
      ..addObserver(this)
      ..addTimingsCallback(_onFrames)
      ..addPostFrameCallback((_) {
        if (!mounted) return;
        _statistics.note(LogLine.start(clock.now().difference(ref.read(startedAtProvider))));
      });
    interruptions.addListener(_onInterruption);
    // Whoever switches the statistics on begins a visit then.
    ref.listenManual(statisticsProvider, (_, id) {
      if (id != null) _beginVisit();
    });
    storageErrors.addListener(_onStorageError);
    _beginVisit();
    if (storageErrors.value > 0) _onStorageError();
    unawaited(_lookBack());
  }

  /// Tells of crashes before this start of the app, and then of everything that goes wrong in it.
  Future<void> _lookBack() async {
    final since = _statistics.crashesUntil ?? clock.now();
    final (:device, :crashes) = await ref.read(pastRunProvider)(since);
    if (!mounted) return;
    _statistics
      ..device = device
      ..reportCrashes(crashes);
    _errors.tellTo(_statistics.report);
  }

  @override
  void didUpdateWidget(UsageWatcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.location == oldWidget.location) return;
    ref.read(statisticsProvider.notifier).openPage(widget.page);
    _countArea();
  }

  @override
  void dispose() {
    if (_listener case final listener?) {
      listener.dispose();
      _errors.stopTelling();
      WidgetsBinding.instance
        ..removeObserver(this)
        ..removeTimingsCallback(_onFrames);
      interruptions.removeListener(_onInterruption);
      storageErrors.removeListener(_onStorageError);
      _nextMark?.cancel();
      _statistics.stop();
    }
    super.dispose();
  }

  void _beginVisit() {
    _statistics
      ..startVisit()
      ..openPage(widget.page);
    _countArea();
    _measure();
  }

  void _countArea() {
    if (UsageWatcher.areaAt(widget.location) case final area?) {
      ref.read(countProvider)(Event.areaUse(area));
    }
  }

  void _measure() {
    _marks = 0;
    _seen
      ..reset()
      ..start();
    _waitForMark();
  }

  void _waitForMark() {
    _nextMark?.cancel();
    if (_marks == Event.visitMarks.length) return;
    final minutes = Event.visitMarks[_marks];
    _nextMark = Timer(Duration(minutes: minutes) - _seen.elapsed, () {
      _marks++;
      _statistics.count(Event.visitContinue(minutes));
      _waitForMark();
    });
  }

  void _onLeave() {
    _leftAt = clock.now();
    _seen.stop();
    _nextMark?.cancel();
    _statistics.hurry();
  }

  void _onReturn() {
    if (_leftAt case final time? when clock.now().difference(time) > _longPause) {
      return _beginVisit();
    }
    _seen.start();
    _waitForMark();
  }

  void _onStorageError() => _statistics.count(Event.fail(Part.storage));

  void _onInterruption() => _statistics.note(LogLine.interruption());

  @override
  void didHaveMemoryPressure() => _statistics.note(LogLine.lowMemory());

  void _onFrames(List<FrameTiming> timings) {
    for (final FrameTiming(:buildDuration, :rasterDuration) in timings) {
      if (!_hasSeenFirstFrame) {
        _hasSeenFirstFrame = true;
      } else if (buildDuration >= LogLine.longFreeze || rasterDuration >= LogLine.longFreeze) {
        _statistics.note(LogLine.freeze(build: buildDuration, draw: rasterDuration));
      }
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
