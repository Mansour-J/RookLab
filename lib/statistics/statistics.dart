import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/statistics/error_report.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/log_line.dart';
import 'package:rooklab/statistics/outbox.dart';
import 'package:rooklab/statistics/post_hog.dart';
import 'package:rooklab/statistics/trail.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/first_use.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/saved_text.dart';
import 'package:rooklab/storage/setting.dart';

/// Whether RookLab counts what the user does. Nobody is asked, but they can switch it off in the settings.
final countsUseProvider = SettingProvider<bool>(
  () => Setting(PreferenceKey.countsUse, choices: const {'on': true, 'off': false}, fallback: true),
);

/// Where the number of this device and what waits to be sent are kept.
///
/// Overridden in `loadApp`, because it has to be read before the first frame.
final savedStatisticsProvider = Provider<SavedText>(
  (ref) => throw StateError('savedStatisticsProvider has no value until loadApp() overrides it.'),
);

/// The version of the app, which goes with everything that is sent. Overridden in `loadApp`.
final countedVersionProvider = Provider<String>(
  (ref) => throw StateError('countedVersionProvider has no value until loadApp() overrides it.'),
);

/// A random number for this device. It is only there to tell apart what different people do. Nobody can find
/// out from it who they are.
///
/// Null if nothing is counted: the user has switched it off, or this build has nowhere to send it.
final statisticsProvider = NotifierProvider<Statistics, String?>(Statistics.new);

/// Counts an [Event], unless the user has switched that off. It cannot fail, and nobody has to wait for it.
final countProvider = Provider<void Function(Event event)>(
  (ref) => ref.watch(statisticsProvider.notifier).count,
);

/// Writes a [LogLine], unless the user has switched the statistics off. It cannot fail either.
final noteProvider = Provider<void Function(LogLine line)>(
  (ref) => ref.watch(statisticsProvider.notifier).note,
);

class Statistics extends Notifier<String?> {
  /// More than this in a visit says little that is new, and there may be one in every frame.
  static const maxReports = 20;

  /// How often the log is sent in a visit because of a [LogLine], for the same reason. With an error it always is.
  static const maxLogs = 20;

  /// Only there if something is counted.
  Outbox? _outbox;

  /// Apart from the events, so that neither has to wait for the other.
  Outbox? _logs;

  /// Since when the user has had the app.
  DateTime? _since;

  /// What the user does in this run of the app, and did last in the one before.
  Trail? _trail;
  Trail? _lastTrail;

  /// Until when it is known whether the app has crashed.
  DateTime? _crashesUntil;

  /// What goes with an error about the device. It takes a moment until that is known.
  DeviceFacts device = (processor: null, systemVersion: null);

  /// What need not be said again in this visit.
  final _told = <String>{};
  final _reported = <String>{};

  int _logsInVisit = 0;

  @override
  String? build() {
    if (ref.watch(statisticsTargetProvider) == null) return null;
    ref
      ..onDispose(stop)
      ..listen(countsUseProvider, (_, isOn) => state = isOn ? _begin() : _forget());
    final saved = _read(ref.watch(savedStatisticsProvider).initial);
    if (!ref.read(countsUseProvider)) return saved == null ? null : _forget();
    return switch (saved) {
      {'id': final String id, 'since': final int since, 'waiting': final List<Object?> waiting} =>
        _open(
          id,
          DateTime.fromMillisecondsSinceEpoch(since),
          messages: waiting.whereType(),
          logs: switch (saved) {
            {'waitingLogs': final List<Object?> logs} => logs.whereType(),
            _ => const [],
          },
          lastTrail: Trail.read(saved['trail']),
          crashesUntil: switch (saved) {
            {'crashesUntil': final int time} => DateTime.fromMillisecondsSinceEpoch(time),
            _ => null,
          },
        ),
      _ => _begin(),
    };
  }

  static Object? _read(String? text) {
    try {
      return text == null ? null : jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  /// Nothing connects the new number with one that was here before.
  String _begin() => _open(newId(), readFirstUse(ref.read(databaseProvider)) ?? clock.now());

  String _open(
    String id,
    DateTime since, {
    Iterable<Message> messages = const [],
    Iterable<Message> logs = const [],
    Trail? lastTrail,
    DateTime? crashesUntil,
  }) {
    _since = since;
    _trail = Trail(version: ref.read(countedVersionProvider));
    _lastTrail = lastTrail;
    // What was before that is over: nobody knows in which version it was, or the user did not want it to be told.
    _crashesUntil = crashesUntil ?? clock.now();
    _outbox = Outbox(_postHog.sendEvents, messages: messages, onChanged: () => _keep(id));
    _logs = Outbox(
      _postHog.sendLogs,
      messages: logs,
      most: Outbox.maxLogs,
      onChanged: () => _keep(id),
    );
    return id;
  }

  /// Keeps what the next start of the app has to know.
  void _keep(String id) => _save(
    () => jsonEncode({
      'version': 1,
      'id': id,
      'since': _since?.millisecondsSinceEpoch,
      'waiting': _outbox?.messages,
      'waitingLogs': _logs?.messages,
      'trail': _trail,
      'crashesUntil': _crashesUntil?.millisecondsSinceEpoch,
    }),
  );

  /// Leaves neither the number nor what still waits to be sent.
  String? _forget() {
    stop();
    _outbox = _logs = _since = _trail = _lastTrail = _crashesUntil = null;
    _save(() => '');
    return null;
  }

  void _save(String Function() text) => ref.read(savedStatisticsProvider).save(text);

  PostHog get _postHog => PostHog(
    ref.read(statisticsTargetProvider)!,
    version: ref.read(countedVersionProvider),
    send: ref.read(sendJsonProvider),
  );

  void count(Event event) {
    if ((state, _outbox) case (final id?, final outbox?)) {
      _trail?.addEvent(event);
      if (event.kind.isOncePerVisit && !_told.add('$event')) return;
      outbox.add(_postHog.write(event, id: id));
    }
  }

  /// The user is on this [page], as its address is in the code. That is not sent, unless an error follows.
  void openPage(String page) {
    if (state case final id? when page != _trail?.page) {
      _trail?.open(page);
      _keep(id);
    }
  }

  /// Something else that helps to understand what goes wrong. It waits in the log until something does. If this [line]
  /// says so itself, all of them are sent.
  void note(LogLine line) {
    if ((state, _trail) case (final id?, final trail?)) {
      trail.addLine(line);
      if (line.kind.level.isTrouble && _logsInVisit < maxLogs) {
        _logsInVisit++;
        _sendLog(trail);
      }
      _keep(id);
    }
  }

  /// Something went wrong in the app. Like an event, it can be told at any time, and counts once in a visit.
  void report(ErrorReport report) => _report(report, _trail);

  /// What is known about crashes begins here.
  DateTime? get crashesUntil => _crashesUntil;

  /// Tells of the [crashes] since [crashesUntil], which the app can only do when it is started again.
  void reportCrashes(Iterable<ErrorReport> crashes) {
    if (state case final id?) {
      for (final crash in crashes) {
        _report(crash, _lastTrail ?? _trail);
      }
      _crashesUntil = clock.now();
      _keep(id);
    }
  }

  void _report(ErrorReport report, Trail? trail) {
    if ((state, _outbox, trail) case (final id?, final outbox?, final trail?)) {
      if (_reported.length >= maxReports || !_reported.add(report.key)) return;
      outbox.add(_postHog.writeReport(report, id: id, trail: trail, device: device));
      trail.addError(report);
      _sendLog(trail);
    }
  }

  void _sendLog(Trail trail) {
    if ((state, _logs) case (final id?, final logs?)) {
      logs.add(_postHog.writeLog(trail.takeUnsent(), id: id, trail: trail, device: device));
    }
  }

  /// The user has opened the app, comes back to it after a long time, or has just switched this on.
  void startVisit() {
    _told.clear();
    _reported.clear();
    _logsInVisit = 0;
    _trail?.startVisit();
    if (_since case final since?) {
      count(Event.visitStart(days: clock.now().difference(since).inDays));
    }
  }

  /// The user turns to something else.
  void hurry() {
    _outbox?.hurry();
    _logs?.hurry();
  }

  /// Nothing more is sent until the app is started again.
  void stop() {
    _outbox?.close();
    _logs?.close();
  }
}
