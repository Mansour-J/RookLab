import 'dart:collection';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:rooklab/statistics/error_report.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/log_line.dart';
import 'package:rooklab/storage/new_id.dart';

/// Something in the log: the name of a page, an event, an error, or a [LogLine].
typedef Step = ({DateTime time, LogLevel level, String words, Map<String, Object> facts});

/// The log: what the app and the user did last, in which version of the app. It is only sent when something goes wrong.
///
/// It is kept on the device, so that the app can still say it when it is started again after a crash.
class Trail {
  Trail({
    required this.version,
    String? session,
    this.page,
    Iterable<Step> steps = const [],
    this._unsent = 0,
  }) : session = session ?? newUuid(clock.now()),
       _steps = Queue.of(steps);

  /// What [toJson] has made. Null if it is something else.
  static Trail? read(Object? json) => switch (json) {
    {
      'version': final String version,
      'session': final String session,
      'steps': final List<Object?> steps,
      'unsent': final int unsent,
    } =>
      Trail(
        version: version,
        session: session,
        page: switch (json) {
          {'page': final String page} => page,
          _ => null,
        },
        steps: [for (final step in steps) ?_readStep(step)],
        unsent: unsent,
      ),
    _ => null,
  };

  static Step? _readStep(Object? json) => switch (json) {
    [final int time, final int level, final String words, final Map<String, Object?> facts]
        when level >= 0 && level < LogLevel.values.length =>
      (
        time: DateTime.fromMillisecondsSinceEpoch(time),
        level: LogLevel.values[level],
        words: words,
        facts: {for (final MapEntry(:key, :value) in facts.entries) key: ?value},
      ),
    _ => null,
  };

  /// How many are kept until they are sent.
  static const maxSteps = 100;

  /// How many of them an error has.
  static const maxStepsOfError = 20;

  final String version;

  /// A random number for this visit, by which PostHog shows an error together with the log.
  String session;

  /// The page that is open. It is the address as it is in the code, such as `/games/players/:site/:name`, and not the
  /// one with the name of a player in it.
  String? page;

  /// Those that were sent stay, because they also help to understand the next error.
  final Queue<Step> _steps;

  /// How many of the last ones were not sent yet.
  int _unsent;

  void startVisit() => session = newUuid(clock.now());

  void open(String page) {
    this.page = page;
    _add(words: page);
  }

  void addEvent(Event event) => _add(words: event.kind.key, facts: event.toJson());

  void addLine(LogLine line) =>
      _add(words: line.kind.words, level: line.kind.level, facts: line.facts);

  void addError(ErrorReport report) => _add(
    time: report.time,
    words: [report.type, if (report.reason.isNotEmpty) report.reason].join(': '),
    level: report.isCrash ? LogLevel.fatal : LogLevel.error,
  );

  void _add({
    DateTime? time,
    required String words,
    LogLevel level = LogLevel.info,
    Map<String, Object> facts = const {},
  }) {
    _steps.add((time: time ?? clock.now(), level: level, words: words, facts: facts));
    if (_steps.length > maxSteps) _steps.removeFirst();
    _unsent = math.min(_unsent + 1, maxSteps);
  }

  /// The steps that were not sent yet. Now they are.
  List<Step> takeUnsent() {
    final steps = _steps.skip(math.max(0, _steps.length - _unsent)).toList();
    _unsent = 0;
    return steps;
  }

  /// What was done until this [time], in the form that PostHog has for it.
  List<Map<String, Object?>> stepsUntil(DateTime time) {
    final steps = _steps.where((step) => !step.time.isAfter(time)).toList();
    return [
      for (final (:time, :words, :facts, level: _) in steps.skip(
        math.max(0, steps.length - maxStepsOfError),
      ))
        {
          r'$message': facts.isEmpty ? words : '$words $facts',
          r'$timestamp': time.toUtc().toIso8601String(),
        },
    ];
  }

  Map<String, Object?> toJson() => {
    'version': version,
    'session': session,
    'page': ?page,
    'steps': [
      for (final (:time, :level, :words, :facts) in _steps)
        [time.millisecondsSinceEpoch, level.index, words, facts],
    ],
    'unsent': _unsent,
  };
}
