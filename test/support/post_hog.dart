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

  /// Everything that has left the device, whether it was taken or not.
  final requests = <({Uri address, Map<String, String> headers, Map<String, Object?> body})>[];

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
    final batch = (body['batch']! as List).cast<Map<String, Object?>>();
    requests.add((address: address, headers: headers, body: body));
    await sending?.future;
    if (isOffline) throw const OnlineException(OnlineProblem.notConnected);
    if (answer case final answer?) return answer(batch);
    events.addAll(batch);
    return (status: 200, text: resultOf(batch, (_) => 'ok'), retryAfter: null);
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
  }
}
