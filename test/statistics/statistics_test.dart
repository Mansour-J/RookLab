import 'dart:async';
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/outbox.dart';
import 'package:rooklab/statistics/post_hog.dart';
import 'package:rooklab/statistics/statistics.dart';

import '../support/app.dart';
import '../support/post_hog.dart';

const _file = 'statistics.json';
const _aMoment = Duration(seconds: 10);
const _aDay = Duration(days: 1);

void main() {
  late FakePostHog postHog;
  setUp(() => postHog = FakePostHog());

  Statistics statisticsOf(WidgetTester tester) =>
      tester.container().read(statisticsProvider.notifier);

  Future<void> start(WidgetTester tester) => tester.startApp(onBoard: false, postHog: postHog);

  /// Starts the app, and says yes. After an hour, nothing is counted by itself any more in this visit.
  Future<void> startAndAllow(WidgetTester tester) async {
    await start(tester);
    statisticsOf(tester).allow(isInSettings: true);
    await tester.pump(const Duration(hours: 1));
    await tester.pump(_aMoment);
    expect(postHog.told.last, 'app:visit_continue {minutes: 60}');
    postHog.clear();
  }

  /// Something that can be counted at any time.
  void remove(WidgetTester tester, Item item) =>
      tester.container().read(countProvider)(Event.itemRemove(item));

  Map<String, Object?> saved() => jsonDecode(savedTexts[_file]!) as Map<String, Object?>;

  testWidgets('sends and keeps nothing before the user has agreed', (tester) async {
    await start(tester);
    for (final page in ['puzzles', 'openings', 'traps', 'storm', 'streak']) {
      await tester.openAt('/training/$page');
      await tester.pump(const Duration(minutes: 5));
    }
    remove(tester, Item.game);
    await tester.pump(_aDay);
    expect(postHog.requests, isEmpty);
    expect(savedTexts, isNot(contains(_file)));
  });

  testWidgets('says what has happened, with a random number and nothing else about the user', (
    tester,
  ) async {
    await start(tester);
    statisticsOf(tester).allow(isInSettings: true);
    final id = (tester.container().read(statisticsProvider) as Allowed).id;
    await tester.pump(_aMoment);

    final (:address, :headers, :body) = postHog.requests.single;
    expect(address, Uri.parse('https://statistics.test/i/v1/analytics/events'));
    final now = clock.now();
    void isNow(Object? time) =>
        expect(DateTime.parse('$time').difference(now).inSeconds.abs(), lessThan(15));
    expect(headers, {
      'Authorization': 'Bearer phc_test',
      'PostHog-Sdk-Info': 'rooklab/$appVersion',
      'PostHog-Request-Id': matches(_uuid),
      'PostHog-Attempt': '1',
      'PostHog-Request-Timestamp': endsWith('Z'),
    });
    isNow(headers['PostHog-Request-Timestamp']);
    expect(body.keys, {'created_at', 'batch'});
    isNow(body['created_at']);

    final [allow, visit] = postHog.events;
    expect(allow.keys, {'event', 'uuid', 'distinct_id', 'timestamp', 'options', 'properties'});
    expect(allow['event'], 'app:statistics_allow');
    expect(allow['distinct_id'], id);
    expect(allow['uuid'], matches(_uuid));
    expect(allow['timestamp'], endsWith('Z'));
    isNow(allow['timestamp']);
    expect(allow['options'], {'process_person_profile': false});
    expect(allow['properties'], {
      'asked_after': 'settings',
      'progress': 'nothing',
      'days_of_use': '0',
      'app_version': appVersion,
      'system': 'android',
      'layout': 'compact',
      r'$geoip_disable': true,
    });
    expect(visit['event'], 'app:visit_start');
    expect(visit['distinct_id'], id);
    expect(visit['uuid'], isNot(allow['uuid']));
  });

  testWidgets('sends several events together, and soon if the user turns to something else', (
    tester,
  ) async {
    await startAndAllow(tester);
    remove(tester, Item.game);
    await tester.pump(const Duration(seconds: 6));
    remove(tester, Item.player);
    expect(postHog.requests, isEmpty);
    await tester.pump(const Duration(seconds: 4));
    expect(postHog.requests, hasLength(1));
    expect(postHog.told, ['app:item_remove {item: game}', 'app:item_remove {item: player}']);

    remove(tester, Item.opening);
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(postHog.told, hasLength(3));
    // There is nothing more to send.
    await tester.pump(_aDay);
    expect(postHog.requests, hasLength(2));
    tester.binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  });

  testWidgets('forgets the number and what still waits when the user no longer agrees', (
    tester,
  ) async {
    await startAndAllow(tester);
    final id = (tester.container().read(statisticsProvider) as Allowed).id;
    expect(savedTexts[_file], contains(id));
    postHog.isOffline = true;
    remove(tester, Item.game);
    await tester.pump(_aMoment);
    expect(postHog.requests, hasLength(1));
    expect(savedTexts[_file], contains('app:item_remove'));

    statisticsOf(tester).refuse();
    await tester.pump(_aMoment);
    expect(saved(), {'version': 1, 'answer': 'no'});
    postHog.isOffline = false;
    remove(tester, Item.player);
    await tester.openAt('/training/puzzles');
    await tester.pump(_aDay);
    expect(postHog.requests, hasLength(1));

    await start(tester);
    expect(tester.container().read(statisticsProvider), isA<Refused>());
    remove(tester, Item.player);
    await tester.pump(_aDay);
    expect(postHog.requests, hasLength(1));

    // Nobody can tell that it is the same person.
    statisticsOf(tester).allow(isInSettings: true);
    expect((tester.container().read(statisticsProvider) as Allowed).id, isNot(id));
  });

  testWidgets('does not bring anything back that was under way when the user said no', (
    tester,
  ) async {
    await startAndAllow(tester);
    postHog.sending = Completer();
    remove(tester, Item.game);
    await tester.pump(_aMoment);
    remove(tester, Item.player);
    statisticsOf(tester).refuse();
    postHog.sending!.complete();
    await tester.pump(_aDay);
    expect(postHog.requests, hasLength(1));
    expect(saved(), {'version': 1, 'answer': 'no'});
  });

  testWidgets('goes on after a restart with what could not be sent', (tester) async {
    await startAndAllow(tester);
    final consent = tester.container().read(statisticsProvider) as Allowed;
    postHog.isOffline = true;
    remove(tester, Item.game);
    await tester.pump(_aMoment);
    final first = postHog.requests.single;

    postHog.isOffline = false;
    await start(tester);
    expect((tester.container().read(statisticsProvider) as Allowed).id, consent.id);
    await tester.pump(_aMoment);
    expect(postHog.told, ['app:item_remove {item: game}', 'app:visit_start']);
    // So that it is not counted twice if it had arrived after all.
    expect(first.body['batch'], [containsPair('uuid', postHog.events.first['uuid'])]);
    expect((saved()['waiting']! as List), isEmpty);
  });

  testWidgets('tries again later and later, and says that it is not the first time', (
    tester,
  ) async {
    await startAndAllow(tester);
    postHog.isOffline = true;
    remove(tester, Item.game);
    await tester.pump(_aMoment);

    var longest = Duration.zero;
    for (var attempt = 2; attempt <= 12; attempt++) {
      var waited = Duration.zero;
      while (postHog.requests.length < attempt) {
        await tester.pump(const Duration(seconds: 5));
        waited += const Duration(seconds: 5);
      }
      if (attempt == 2) {
        expect(waited.inSeconds, inInclusiveRange(30, 65));
        // What comes meanwhile waits for the next request, and does not bring it forward.
        remove(tester, Item.player);
        statisticsOf(tester).hurry();
      }
      expect(waited, lessThanOrEqualTo(const Duration(hours: 1, seconds: 5)));
      if (waited > longest) longest = waited;
    }
    expect(longest, greaterThanOrEqualTo(const Duration(minutes: 30)));
    expect(
      [for (final request in postHog.requests) request.headers['PostHog-Attempt']],
      [for (var attempt = 1; attempt <= 12; attempt++) '$attempt'],
    );
    expect({
      for (final request in postHog.requests) request.headers['PostHog-Request-Id'],
    }, hasLength(1));
    expect({
      for (final request in postHog.requests) request.headers['PostHog-Request-Timestamp'],
    }, hasLength(12));

    postHog.isOffline = false;
    await tester.pump(const Duration(hours: 1, minutes: 1));
    expect(postHog.told, ['app:item_remove {item: game}', 'app:item_remove {item: player}']);
    expect(postHog.requests.last.headers['PostHog-Attempt'], '1');
  });

  testWidgets('leaves PostHog alone for as long as it wants', (tester) async {
    await startAndAllow(tester);
    postHog.answer = (_) => (status: 429, text: '', retryAfter: const Duration(hours: 5));
    remove(tester, Item.game);
    await tester.pump(_aMoment);
    await tester.pump(const Duration(hours: 4, minutes: 59));
    expect(postHog.requests, hasLength(1));
    await tester.pump(const Duration(minutes: 1));
    expect(postHog.requests, hasLength(2));
  });

  testWidgets('sends only those again that PostHog asks for', (tester) async {
    await startAndAllow(tester);
    postHog.answer = (events) => (
      status: 200,
      text: FakePostHog.resultOf(
        events,
        (event) => FakePostHog.describe(event).contains('player') ? 'retry' : 'drop',
      ),
      retryAfter: null,
    );
    remove(tester, Item.game);
    remove(tester, Item.player);
    await tester.pump(_aMoment);
    postHog.answer = null;
    await tester.pump(const Duration(minutes: 1));
    expect(postHog.requests, hasLength(2));
    expect(postHog.told, ['app:item_remove {item: player}']);
    expect(postHog.requests.last.headers['PostHog-Attempt'], '2');
  });

  for (final status in [400, 401, 402, 403, 413, 415, 302]) {
    testWidgets('gives up what is answered with $status, because it always would be', (
      tester,
    ) async {
      await startAndAllow(tester);
      postHog.answer = (_) => (status: status, text: 'no', retryAfter: null);
      remove(tester, Item.game);
      await tester.pump(_aMoment);
      await tester.pump(_aDay);
      expect(postHog.requests, hasLength(1));
      expect((saved()['waiting']! as List), isEmpty);
    });
  }

  for (final status in [404, 408, 429, 500, 502, 503, 504]) {
    testWidgets('tries again after $status', (tester) async {
      await startAndAllow(tester);
      postHog.answer = (_) => (status: status, text: '', retryAfter: null);
      remove(tester, Item.game);
      await tester.pump(_aMoment);
      postHog.answer = null;
      await tester.pump(const Duration(minutes: 1));
      expect(postHog.told, ['app:item_remove {item: game}']);
    });
  }

  for (final text in ['', '<html>', '[]', '{"results": 1}', '{"results": {}}']) {
    testWidgets('takes "$text" for a yes', (tester) async {
      await startAndAllow(tester);
      postHog.answer = (_) => (status: 200, text: text, retryAfter: null);
      remove(tester, Item.game);
      await tester.pump(_aMoment);
      await tester.pump(_aDay);
      expect(postHog.requests, hasLength(1));
    });
  }

  testWidgets('keeps no more than fits, and nothing that is too old', (tester) async {
    await startAndAllow(tester);
    postHog.isOffline = true;
    remove(tester, Item.opening);
    for (var i = 0; i < Outbox.maxMessages; i++) {
      remove(tester, Item.game);
    }
    await tester.pump(_aMoment);
    var waiting = saved()['waiting']! as List;
    expect(waiting, hasLength(Outbox.maxMessages));
    expect('$waiting', isNot(contains('opening')));

    await tester.pump(Outbox.maxAge);
    remove(tester, Item.player);
    await tester.pump(const Duration(hours: 1, minutes: 1));
    waiting = saved()['waiting']! as List;
    expect(waiting, hasLength(1));

    // What was asked for again and is too old now is not sent any more.
    postHog
      ..clear()
      ..isOffline = false;
    await tester.pump(const Duration(hours: 1, minutes: 1));
    expect(postHog.told, ['app:item_remove {item: player}']);
  });

  testWidgets('does not send everything at once after a long time', (tester) async {
    await startAndAllow(tester);
    postHog.isOffline = true;
    for (var i = 0; i < 120; i++) {
      remove(tester, Item.game);
    }
    await tester.pump(_aMoment);
    postHog
      ..clear()
      ..isOffline = false;
    await tester.pump(const Duration(minutes: 1));
    expect(
      [for (final request in postHog.requests) (request.body['batch']! as List).length],
      [50, 50, 20],
    );
    expect({for (final event in postHog.events) event['uuid']}, hasLength(120));
  });

  for (final text in ['', '{', '[]', '{"version": 1, "answer": "yes"}', '{"answer": "perhaps"}']) {
    testWidgets('has no answer if the file is damaged: $text', (tester) async {
      savedTexts[_file] = text;
      await start(tester);
      expect(tester.container().read(statisticsProvider), consentWithoutAnswer);
      await tester.pump(_aDay);
      expect(postHog.requests, isEmpty);
    });
  }

  testWidgets('drops what waits if nobody can tell when it was', (tester) async {
    savedTexts[_file] = jsonEncode({
      'version': 1,
      'answer': 'yes',
      'id': 'a',
      'waiting': [
        1,
        {'event': 'app:visit_start'},
        {'event': 'app:visit_start', 'timestamp': 'yesterday'},
      ],
    });
    await start(tester);
    await tester.pump(_aMoment);
    expect(postHog.told, ['app:visit_start']);
    expect(postHog.events.single['distinct_id'], 'a');
  });

  testWidgets('neither counts nor asks in a build without a key', (tester) async {
    await tester.startApp(onBoard: false);
    expect(tester.container().read(statisticsTargetProvider), isNull);
    final statistics = statisticsOf(tester)
      ..allow(isInSettings: true)
      ..startVisit()
      ..hurry();
    remove(tester, Item.game);
    await tester.pump(_aDay);
    statistics.refuse();
    await tester.pump(_aDay);
    expect(tester.container().read(statisticsProvider), isA<NoStatistics>());
    expect(savedTexts, isNot(contains(_file)));
  });

  test('says of every event that it is a test, if it is one', () {
    StatisticsTarget targetOf(String key, {bool isTest = false}) =>
        statisticsTarget(key: key, host: 'http://127.0.0.1:8000', isTest: isTest)!;
    expect(statisticsTarget(key: '', host: 'http://127.0.0.1:8000', isTest: true), isNull);

    Map<String, Object?> write({required bool isTest}) =>
        PostHog(
              targetOf('phc', isTest: isTest),
              version: '1.0.0',
              send: (_, _, {headers = const {}}) async => throw UnimplementedError(),
            ).write(Event.visitStart(), id: 'a')['properties']!
            as Map<String, Object?>;

    TestWidgetsFlutterBinding.ensureInitialized();
    expect(write(isTest: true), containsPair('is_test', true));
    // Our filter leaves out whatever has it, even if it is false.
    expect(write(isTest: false), isNot(contains('is_test')));
    expect('${targetOf('phc').address}', 'http://127.0.0.1:8000/i/v1/analytics/events');
  });
}

final _uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-7[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
