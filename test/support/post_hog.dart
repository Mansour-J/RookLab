import 'dart:async';
import 'dart:convert';

import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/statistics/post_hog.dart';

/// Takes what the app has counted, and remembers it.
class FakePostHog {
  static final StatisticsTarget target = statisticsTarget(
    key: 'phc_test',
    host: 'https://statistics.test',
    isTest: false,
  )!;

  /// Everything that has left the device for the statistics, whether it was taken or not.
  final requests = <({Uri address, Map<String, String> headers, Map<String, Object?> body})>[];

  /// The same for the log.
  final logRequests = <({Uri address, Map<String, String> headers, Map<String, Object?> body})>[];

  /// The lines of the log that it has taken.
  final lines = <Map<String, Object?>>[];

  /// What it says to the log instead of taking it.
  WebAnswer? logAnswer;

  /// The events that it has taken.
  final events = <Map<String, Object?>>[];

  /// What it answers instead of taking everything.
  WebAnswer Function(List<Map<String, Object?>> events)? answer;

  /// Whether the device has no connection.
  bool isOffline = false;

  /// Holds back the answer until it is complete.
  Completer<void>? sending;

  Future<WebAnswer> sendJson(
    Uri address,
    Object json, {
    Map<String, String> headers = const {},
  }) async {
    // As it arrives there.
    final body = jsonDecode(jsonEncode(json)) as Map<String, Object?>;
    if (address == target.logs) {
      logRequests.add((address: address, headers: headers, body: body));
      if (isOffline) throw const OnlineException(OnlineProblem.notConnected);
      if (logAnswer case final answer?) return answer;
      lines.addAll(_linesIn(body));
      return (status: 200, text: '{}', retryAfter: null);
    }
    final batch = (body['batch']! as List).cast<Map<String, Object?>>();
    requests.add((address: address, headers: headers, body: body));
    await sending?.future;
    if (isOffline) throw const OnlineException(OnlineProblem.notConnected);
    if (answer case final answer?) return answer(batch);
    events.addAll(batch);
    return (status: 200, text: resultOf(batch, (_) => 'ok'), retryAfter: null);
  }

  static Iterable<Map<String, Object?>> _linesIn(Map<String, Object?> body) => [
    for (final part in (body['resourceLogs']! as List).cast<Map<String, Object?>>())
      for (final scope in (part['scopeLogs']! as List).cast<Map<String, Object?>>())
        ...(scope['logRecords']! as List).cast<Map<String, Object?>>(),
  ];

  /// What OpenTelemetry has as a list, by its names.
  static Map<String, Object?> attributesOf(Map<String, Object?> line) => {
    for (final attribute in (line['attributes']! as List).cast<Map<String, Object?>>())
      attribute['key']! as String: (attribute['value']! as Map).values.single,
  };

  /// What the lines say: `warn a download has failed {download: maia, problem: no_room}`.
  List<String> get log => [for (final line in lines) describeLine(line)];

  static String describeLine(Map<String, Object?> line) {
    final facts = attributesOf(line)
      ..remove('posthogDistinctId')
      ..remove('sessionId');
    final level = '${line['severityText']}'.toLowerCase();
    return [level, (line['body']! as Map)['stringValue'], if (facts.isNotEmpty) facts].join(' ');
  }

  /// The text of an answer that has a result for every event.
  static String resultOf(
    List<Map<String, Object?>> events,
    String Function(Map<String, Object?> event) result,
  ) => jsonEncode({
    'results': {
      for (final event in events) event['uuid']! as String: {'result': result(event)},
    },
  });

  /// The names of the events, and what is said about them: `app:area_use {area: puzzles}`. Errors are in a form of
  /// their own: `error: StateError, in a provider`.
  List<String> get told => [for (final event in events) describe(event)];

  static String describe(Map<String, Object?> event) {
    if (event['properties'] case {
      r'$exception_list': [{'type': final String type, 'value': final String reason}],
    }) {
      return 'error: $type, $reason';
    }
    final about = {...event['properties']! as Map<String, Object?>}
      ..removeWhere((key, _) => _always.contains(key));
    return about.isEmpty ? '${event['event']}' : '${event['event']} $about';
  }

  /// What every event has.
  static const _always = {'app_version', 'system', 'layout', 'is_test', r'$geoip_disable'};

  /// Forgets what there was so far.
  void clear() {
    requests.clear();
    events.clear();
    logRequests.clear();
    lines.clear();
  }
}
