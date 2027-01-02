// Breaks the app, and checks what its maker hears of it. STATISTICS.md says what that is.
import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/app/error_log.dart';
import 'package:rooklab/app/failed_start.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/statistics/error_report.dart';
import 'package:rooklab/statistics/post_hog.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/saved_text.dart';
import 'package:rooklab/training/puzzles.dart';

import '../support/app.dart';
import '../support/post_hog.dart';

String _somebody([Map<String, Object?> more = const {}]) =>
    jsonEncode({'version': 1, 'id': 'somebody', 'since': 0, 'waiting': <Object>[], ...more});

void main() {
  late FakePostHog postHog;
  late ErrorLog errors;

  setUp(() {
    postHog = FakePostHog();
    errors = ErrorLog();
  });

  Map<String, Object?> propertiesOf(Map<String, Object?> event) =>
      event['properties']! as Map<String, Object?>;

  /// The reports that were sent since the last time.
  Future<List<Map<String, Object?>>> takeReports(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    final reports = [
      for (final event in postHog.events)
        if (event['event'] == r'$exception') event,
    ];
    postHog.clear();
    return reports;
  }

  List<String> stepsOf(Map<String, Object?> report) => [
    for (final step in propertiesOf(report)[r'$exception_steps']! as List)
      '${(step as Map)[r'$message']}',
  ];

  Future<void> start(WidgetTester tester, {List<ErrorReport> crashes = const []}) async {
    savedTexts['statistics.json'] ??= _somebody();
    await tester.startApp(onBoard: false, postHog: postHog, errors: errors, crashes: crashes);
  }

  testWidgets('says what it was, on which page, and what came before it', (tester) async {
    await start(tester);
    await takeReports(tester);
    await tester.openAt('/games/players/lichess/ada');
    await tester.openAt('/training/puzzles');
    errors.add(StateError('No element'), StackTrace.current, isHandled: false);
    final report = (await takeReports(tester)).single;
    expect(propertiesOf(report), {
      r'$exception_list': [
        allOf(containsPair('type', 'StateError'), containsPair('value', 'No element')),
      ],
      r'$exception_level': 'error',
      r'$exception_steps': isNotEmpty,
      'page': '/training/puzzles',
      'processor': 'arm64',
      'system_version': '14',
      'app_version': isNotEmpty,
      'system': 'android',
      'layout': 'compact',
      r'$geoip_disable': true,
    });
    expect(report['distinct_id'], 'somebody');
    expect(report['options'], {'process_person_profile': false});
    expect(stepsOf(report), [
      'app:visit_start {days_of_use: 30+}',
      '/training',
      'the app has started {milliseconds: 0}',
      '/games/players/:site/:name',
      'app:area_use {area: games}',
      'app:action_fail {part: lichess, problem: no_such_player}',
      '/training/puzzles',
      'app:area_use {area: puzzles}',
    ]);
    expect(jsonEncode(report), isNot(contains('ada')));
  });

  testWidgets('says the same only once in a visit, and not too much', (tester) async {
    await start(tester);
    final trace = StackTrace.current;
    for (var i = 0; i < 3; i++) {
      errors.add(StateError('No element'), trace);
    }
    expect(await takeReports(tester), hasLength(1));
    for (var i = 0; i < 100; i++) {
      errors.add(StateError('No element'), null, during: 'number $i');
    }
    expect(await takeReports(tester), hasLength(Statistics.maxReports - 1));
  });

  testWidgets('hears of what fails behind the pages', (tester) async {
    await start(tester);
    await takeReports(tester);
    final broken = FutureProvider<int>((ref) => throw StateError('No element'));
    tester.container().listen(broken, (_, _) {}, onError: (_, _) {});
    await tester.pump();
    final report = (await takeReports(tester)).single;
    expect(FakePostHog.describe(report), 'error: StateError, in a provider: No element');
    tester.container().invalidate(puzzlesProvider);
  });

  testWidgets('tells of errors before the first page', (tester) async {
    errors.add(StateError('No element'), null, during: 'while loading');
    await start(tester);
    expect((await takeReports(tester)).map(FakePostHog.describe), [
      'error: StateError, while loading: No element',
    ]);
  });

  group('a crash', () {
    final crashed = clock.now().subtract(const Duration(hours: 1));
    int timeOf(Duration before) => crashed.subtract(before).millisecondsSinceEpoch;
    ErrorReport crash() => ErrorReport(type: 'SIGSEGV', isCrash: true, time: crashed);

    testWidgets('is told at the next start, with the version and the steps of then', (
      tester,
    ) async {
      savedTexts['statistics.json'] = _somebody({
        'crashesUntil': timeOf(const Duration(days: 1)),
        'trail': {
          'version': '1.15.9',
          'session': 'the one before',
          'page': '/books/:id',
          'steps': [
            [timeOf(const Duration(minutes: 2)), 0, '/books', <String, Object>{}],
            [timeOf(const Duration(minutes: 1)), 0, '/books/:id', <String, Object>{}],
          ],
          'unsent': 2,
        },
      });
      await start(tester, crashes: [crash()]);
      final report = (await takeReports(tester)).single;
      expect(report['timestamp'], crashed.toUtc().toIso8601String());
      expect(stepsOf(report), ['/books', '/books/:id']);
      expect(propertiesOf(report), containsPair('app_version', '1.15.9'));
      expect(propertiesOf(report), containsPair('page', '/books/:id'));
      expect(propertiesOf(report), containsPair(r'$exception_level', 'fatal'));

      // And never again.
      await tester.startApp(onBoard: false, postHog: postHog, crashes: [crash()]);
      expect(await takeReports(tester), isEmpty);
    });

    testWidgets('is none of our business if it was before anybody looked', (tester) async {
      await start(tester, crashes: [crash()]);
      expect(await takeReports(tester), isEmpty);
    });
  });

  testWidgets('says nothing if the user has switched it off', (tester) async {
    storePreferences({PreferenceKey.countsUse.storageKey: 'off'});
    errors.add(StateError('No element'), null, during: 'early');
    await start(tester, crashes: [ErrorReport(type: 'SIGSEGV', isCrash: true)]);
    await tester.openAt('/training/puzzles');
    errors.add(StateError('No element'), StackTrace.current);
    await tester.pump(const Duration(minutes: 1));
    expect(postHog.requests, isEmpty);
    expect(savedTexts['statistics.json'], isEmpty);

    // What was before that is not told afterwards.
    await tester.container().read(countsUseProvider.notifier).select(true);
    expect(await takeReports(tester), isEmpty);
    errors.add(StateError('No element'), StackTrace.current);
    final report = (await takeReports(tester)).single;
    expect(stepsOf(report), isNot(contains('/training')));
  });

  group('if the app does not start at all', () {
    Future<void> fail({bool isOn = true}) async {
      storePreferences({if (!isOn) PreferenceKey.countsUse.storageKey: 'off'});
      addTearDown(savedTexts.clear);
      await tellOfFailedStart(
        errors,
        openText: (_) async => SavedText(initial: _somebody(), write: (_) async {}),
        overrides: [
          statisticsTargetProvider.overrideWithValue(FakePostHog.target),
          sendJsonProvider.overrideWithValue(postHog.sendJson),
        ],
      );
      errors.add(const FormatException(), StackTrace.current, isHandled: false);
      await pumpEventQueue();
    }

    test('its maker hears of it at once', () async {
      await fail();
      expect(postHog.told, ['error: FormatException, ']);
    });

    test('but not if it is switched off', () async {
      await fail(isOn: false);
      expect(postHog.requests, isEmpty);
    });

    test('and nothing else goes wrong because of it', () async {
      await tellOfFailedStart(errors, openText: (_) async => throw MissingPluginException());
      expect(() => errors.add(StateError(''), null), returnsNormally);
    });
  });

  test('a picture that cannot be loaded is no error', () {
    final told = <ErrorReport>[];
    errors
      ..tellTo(told.add)
      ..addDetails(FlutterErrorDetails(exception: Exception(), silent: true));
    expect(told, isEmpty);
  });
}
