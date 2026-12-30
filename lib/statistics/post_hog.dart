import 'dart:convert';
import 'dart:io' show HttpStatus;

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/statistics/event.dart';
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
  Message write(Event event, {required String id}) {
    final now = clock.now();
    return {
      'event': event.kind.key,
      'uuid': newUuid(now),
      'distinct_id': id,
      'timestamp': _write(now),
      'options': {'process_person_profile': false},
      'properties': {
        ...event.toJson(),
        'app_version': _version,
        'system': defaultTargetPlatform.name.toLowerCase(),
        'layout': WindowSize.current.name,
        // Not `false`, because the filter in PostHog leaves out whatever has this.
        if (_target.isTest) 'is_test': true,
        // Or it would look up the place that the address of the sender belongs to.
        r'$geoip_disable': true,
      },
    };
  }

  /// Sends [messages]. Returns those that PostHog does not have yet, because there is no connection or it could
  /// not take them now, and how long it wants to be left alone until they are sent again, if it says so. It
  /// wants the same [request] for them, and the number of the [attempt].
  Future<({List<Message> again, Duration? pause})> send(
    List<Message> messages, {
    required String request,
    required int attempt,
  }) async {
    final now = _write(clock.now());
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

  static String _write(DateTime time) => time.toUtc().toIso8601String();
}
