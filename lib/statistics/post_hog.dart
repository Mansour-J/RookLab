import 'dart:convert';
import 'dart:io' show HttpStatus;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/statistics/error_report.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/trail.dart';
import 'package:rooklab/storage/new_id.dart';

/// Where the statistics go. The [key] only allows to send events, so it need not be a secret.
typedef StatisticsTarget = ({String key, Uri address, bool isTest});

/// Null without a [key].
StatisticsTarget? statisticsTarget({
  required String key,
  required String host,
  required bool isTest,
}) => key.isEmpty
    ? null
    : (key: key, address: Uri.parse(host).resolve('/i/v1/analytics/events'), isTest: isTest);

/// Null in every build but those that we release, which get the key from `.github/workflows/ci.yml`. Such a
/// build counts nothing. So neither tests nor the copies of others can disturb our numbers.
final statisticsTargetProvider = Provider<StatisticsTarget?>(
  (ref) => statisticsTarget(
    key: const String.fromEnvironment('POSTHOG_KEY'),
    host: const String.fromEnvironment('POSTHOG_HOST', defaultValue: 'https://us.i.posthog.com'),
    isTest: !kReleaseMode || const bool.fromEnvironment('POSTHOG_TEST'),
  ),
);

/// What an error can depend on, besides the kind of system: the [processor], such as `arm64`, and the version of the
/// system, such as `14`. Many devices have the same.
typedef DeviceFacts = ({String? processor, String? systemVersion});

/// An event as PostHog takes it.
typedef Message = Map<String, Object?>;

/// Sends events to PostHog in the way that https://posthog.com/docs/api/capture-v1 describes. ARCHITECTURE.md
/// says why this is not left to the packages that PostHog has for it.
class PostHog {
  PostHog(this._target, {required this._version, required this._send});

  final StatisticsTarget _target;

  /// That of the app.
  final String _version;
  final SendJson _send;

  /// What is said about [event], which has just happened. The [id] is all that there is about the user.
  Message write(Event event, {required String id}) =>
      _write(event.kind.key, event.toJson(), id: id, time: clock.now(), version: _version);

  /// What is said about an error. The [trail] says what came before it, and [device] what the app runs on.
  Message writeReport(
    ErrorReport report, {
    required String id,
    required Trail trail,
    DeviceFacts device = (processor: null, systemVersion: null),
  }) => _write(
    r'$exception',
    {
      ...report.toJson(),
      r'$exception_steps': trail.stepsUntil(report.time),
      'page': ?trail.page,
      'processor': ?device.processor,
      'system_version': ?device.systemVersion,
    },
    id: id,
    time: report.time,
    version: trail.version,
  );

  Message _write(
    String name,
    Map<String, Object?> properties, {
    required String id,
    required DateTime time,
    required String version,
  }) => {
    'event': name,
    'uuid': newUuid(clock.now()),
    'distinct_id': id,
    'timestamp': _inWords(time),
    'options': {'process_person_profile': false},
    'properties': {
      ...properties,
      'app_version': version,
      'system': defaultTargetPlatform.name.toLowerCase(),
      'layout': WindowSize.current.name,
      // Not `false`, because the filter in PostHog leaves out whatever has this.
      if (_target.isTest) 'is_test': true,
      // Or it would look up the place that the address of the sender belongs to.
      r'$geoip_disable': true,
    },
  };

  /// Sends [messages]. Returns those that PostHog does not have yet, because there is no connection or it could
  /// not take them now, and how long it wants to be left alone until they are sent again, if it says so. It
  /// wants the same [request] for them, and the number of the [attempt].
  Future<({List<Message> again, Duration? pause})> send(
    List<Message> messages, {
    required String request,
    required int attempt,
  }) async {
    final now = _inWords(clock.now());
    try {
      final (:status, :text, :retryAfter) = await _send(
        _target.address,
        {'created_at': now, 'batch': messages},
        headers: {
          'Authorization': 'Bearer ${_target.key}',
          'PostHog-Sdk-Info': 'rooklab/$_version',
          'PostHog-Request-Id': request,
          'PostHog-Attempt': '$attempt',
          'PostHog-Request-Timestamp': now,
        },
      );
      return (
        again: switch (status) {
          HttpStatus.ok => _notTaken(messages, text),
          HttpStatus.notFound ||
          HttpStatus.requestTimeout ||
          HttpStatus.tooManyRequests ||
          >= 500 => messages,
          // It would say the same the next time.
          _ => const <Message>[],
        },
        pause: retryAfter,
      );
    } on OnlineException {
      // If only the answer was lost, PostHog has them already. Then it knows them by their `uuid`.
      return (again: messages, pause: null);
    }
  }

  /// Those of [messages] that PostHog wants to have again according to its [answer].
  static List<Message> _notTaken(List<Message> messages, String answer) {
    try {
      if (jsonDecode(answer) case {'results': final Map<String, Object?> results}) {
        return [
          for (final message in messages)
            if (results[message['uuid']] case {'result': 'retry'}) message,
        ];
      }
    } on FormatException {
      // It has taken them, whatever it says.
    }
    return const [];
  }

  static String _inWords(DateTime time) => time.toUtc().toIso8601String();
}
