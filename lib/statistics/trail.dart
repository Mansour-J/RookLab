import 'dart:collection';

import 'package:clock/clock.dart';

/// Something that the user did: the name of a page, or an event as the statistics have it.
typedef Step = ({DateTime time, String words});

/// What the user did last, in which version of the app. It goes with an error, and is sent with nothing else.
///
/// It is kept on the device, so that the app can still say it when it is started again after a crash.
class Trail {
  Trail({required this.version, this.page, Iterable<Step> steps = const []})
    : _steps = Queue.of(steps);

  /// What [toJson] has made. Null if it is something else.
  static Trail? read(Object? json) => switch (json) {
    {'version': final String version, 'steps': final List<Object?> steps} => Trail(
      version: version,
      page: switch (json) {
        {'page': final String page} => page,
        _ => null,
      },
      steps: [
        for (final step in steps)
          if (step case [final int time, final String words])
            (time: DateTime.fromMillisecondsSinceEpoch(time), words: words),
      ],
    ),
    _ => null,
  };

  static const maxSteps = 20;

  final String version;

  /// The page that is open. It is the address as it is in the code, such as `/games/players/:site/:name`, and not the
  /// one with the name of a player in it.
  String? page;

  final Queue<Step> _steps;

  void add(String words) {
    _steps.add((time: clock.now(), words: words));
    if (_steps.length > maxSteps) _steps.removeFirst();
  }

  void open(String page) {
    this.page = page;
    add(page);
  }

  /// What was done until this [time], in the form that PostHog has for it.
  List<Map<String, Object?>> stepsUntil(DateTime time) => [
    for (final step in _steps)
      if (!step.time.isAfter(time))
        {r'$message': step.words, r'$timestamp': step.time.toUtc().toIso8601String()},
  ];

  Map<String, Object?> toJson() => {
    'version': version,
    'page': ?page,
    'steps': [
      for (final (:time, :words) in _steps) [time.millisecondsSinceEpoch, words],
    ],
  };
}
