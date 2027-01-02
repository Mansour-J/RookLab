// Goes through the app, and checks what gets into its log, and when somebody else gets to see it. STATISTICS.md has all
// of it.
import 'dart:convert';
import 'dart:ui' show FrameTiming;

import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/app/error_log.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/maia/maia_player.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/statistics/error_report.dart';
import 'package:rooklab/statistics/outbox.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/updates/updates.dart';

import '../support/app.dart';
import '../support/downloads.dart';
import '../support/post_hog.dart';
import '../support/updates.dart';

String _somebody([Map<String, Object?> more = const {}]) =>
    jsonEncode({'version': 1, 'id': 'somebody', 'since': 0, 'waiting': <Object>[], ...more});

void main() {
  late FakePostHog postHog;
  late ErrorLog errors;

  setUp(() {
    postHog = FakePostHog();
    errors = ErrorLog();
    savedTexts['statistics.json'] = _somebody();
  });

  Future<void> start(WidgetTester tester, {DownloadStore? downloads}) =>
      tester.startApp(onBoard: false, postHog: postHog, errors: errors, downloads: downloads);

  void breakSomething([String during = 'something']) =>
      errors.add(StateError('No element'), StackTrace.current, during: during);

  /// The lines that were sent since the last time.
  Future<List<String>> takeLog(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 10));
    final log = postHog.log;
    postHog.clear();
    return log;
  }

  /// What was written since the last time. Only an error gets it out of the app.
  Future<List<String>> readLog(WidgetTester tester) async {
    breakSomething('${clock.now().microsecondsSinceEpoch}');
    return (await takeLog(tester)).where((line) => !line.startsWith('error ')).toList();
  }

  testWidgets('nobody gets it as long as all is well', (tester) async {
    await start(tester);
    await tester.openAt('/training/puzzles');
    await tester.openBoard();
    await tester.container().read(engineIsOnProvider.notifier).select(true);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(hours: 1));
    expect(postHog.events, isNotEmpty);
    expect(postHog.logRequests, isEmpty);
  });

  testWidgets('an error brings along what came before it, and the next one only what is new', (
    tester,
  ) async {
    await start(tester);
    await tester.openAt('/games/players/lichess/ada');
    breakSomething();
    await tester.pump(const Duration(seconds: 10));
    expect(postHog.log, [
      'info app:visit_start {days_of_use: 30+}',
      'info /training',
      'info the app has started {milliseconds: 0}',
      'info /games/players/:site/:name',
      'info app:area_use {area: games}',
      'info app:action_fail {part: lichess, problem: no_such_player}',
      'error StateError: something: No element',
    ]);

    // PostHog finds the two together by this.
    final report = postHog.events.singleWhere((event) => event['event'] == r'$exception');
    expect(report['session_id'], isNotEmpty);
    for (final line in postHog.lines) {
      expect(FakePostHog.attributesOf(line), containsPair('sessionId', report['session_id']));
      expect(FakePostHog.attributesOf(line), containsPair('posthogDistinctId', 'somebody'));
    }
    final (:address, :headers, :body) = postHog.logRequests.single;
    expect(address, Uri.parse('https://statistics.test/i/v1/logs'));
    expect(headers, {'Authorization': 'Bearer phc_test'});
    expect(jsonEncode(body), isNot(contains('ada')));
    postHog.clear();

    await tester.openAt('/play');
    breakSomething('something else');
    expect(await takeLog(tester), ['info /play', 'error StateError: something else: No element']);
  });

  testWidgets('has the time of each line, as PostHog wants it', (tester) async {
    await start(tester);
    breakSomething();
    final now = clock.now();
    await tester.pump(const Duration(seconds: 10));
    final line = postHog.lines.last;
    expect(line['timeUnixNano'], '${now.microsecondsSinceEpoch}000');
    expect(line['observedTimeUnixNano'], line['timeUnixNano']);
    expect(line['severityNumber'], 17);
    expect(line['severityText'], 'ERROR');
  });

  testWidgets('a download says how far it got, and why not further', (tester) async {
    final downloads = FakeDownloads();
    await start(tester, downloads: downloads);
    final notifier = tester.container().read(downloadsProvider.notifier);
    await readLog(tester);
    notifier.start(Download.maia);
    await tester.pump();
    downloads.receive(Download.maia, 2500000);
    await tester.pump();
    interruptions.value++;
    downloads.fail(Download.maia, DownloadProblem.notConnected);
    await tester.pump();
    // That is trouble enough, without an error.
    expect(await takeLog(tester), [
      'info a download begins {download: maia}',
      'info the connection was lost in a file, which goes on',
      'warn a download has failed {download: maia, problem: not_connected, megabytes: 2}',
    ]);

    notifier.start(Download.maia);
    await tester.pump();
    notifier.cancel(Download.maia);
    await tester.pump();
    notifier.start(Download.maia);
    await tester.pump();
    downloads.finish(Download.maia);
    await tester.pumpAndSettle();
    expect(await readLog(tester), [
      'info app:download_finish {download: maia, outcome: failed}',
      'info app:action_fail {part: download, problem: not_connected}',
      'info a download begins {download: maia}',
      'info a download was stopped {download: maia}',
      'info app:download_finish {download: maia, outcome: cancelled}',
      'info a download begins {download: maia}',
      'info a download is there {download: maia}',
      'info app:download_finish {download: maia, outcome: done}',
    ]);
  });

  testWidgets('a new version says each step, and where it ends', (tester) async {
    final installer = FakeInstaller();
    final site = FakeSite();
    await tester.startApp(
      onBoard: false,
      postHog: postHog,
      errors: errors,
      updateInstaller: installer,
      overrides: site.overrides,
    );
    await readLog(tester);
    final updates = tester.container().read(updatesProvider.notifier);
    web.pages.addAll(releasePages('99.0.0'));
    await updates.check('1.0.0');
    updates.download();
    await tester.pumpAndSettle();
    site.arriving.add([1]);
    await tester.pumpAndSettle();
    site.arriving.add([2, 3]);
    await site.arriving.close();
    await tester.pumpAndSettle();
    installer.installing.complete(true);
    await updates.install();
    await tester.pumpAndSettle();
    expect((await readLog(tester)).where((line) => line.contains('a new version')), [
      'info a new version of the app {step: asked}',
      'info a new version of the app {step: found}',
      'info a new version of the app {step: arriving}',
      'info a new version of the app {step: preparing}',
      'info a new version of the app {step: ready}',
      'info a new version of the app {step: installing}',
      'info a new version of the app {step: ready}',
    ]);

    web.problem = OnlineProblem.siteFailed;
    await tester.container().read(updatesProvider.notifier).check('1.0.0');
    expect(
      await takeLog(tester),
      contains('warn a new version could not be had {problem: site_failed}'),
    );
  });

  testWidgets('the engine and Maia say when they begin, and with what', (tester) async {
    await start(tester);
    await tester.openBoard();
    await readLog(tester);
    await tester.container().read(engineIsOnProvider.notifier).select(true);
    await tester.pumpAndSettle();
    final (:threads, :memory, ordinaryMemory: _) = tester.container().read(engineSizeProvider);
    expect(await readLog(tester), [
      'info the engine is asked for',
      'info the engine has started {threads: $threads, megabytes: $memory}',
    ]);

    tester.container().listen(maiaProvider, (_, _) {});
    await tester.pumpAndSettle();
    expect(await readLog(tester), ['info Maia is asked for', 'info Maia has started']);
  });

  testWidgets('the analysis of games says how many there are', (tester) async {
    await start(tester);
    await readLog(tester);
    final library = tester.container().read(gameLibraryProvider.notifier);
    final added = library.add([readGame('1. e4 e5 *').game, readGame('1. d4 d5 *').game]);
    final analyser = tester.container().read(gameAnalyserProvider.notifier)
      ..analyse([for (final (:id, isNew: _) in added) id]);
    await tester.pumpAndSettle();
    for (final (:id, isNew: _) in added) {
      analyser.cancel(id);
    }
    await tester.pumpAndSettle();
    expect((await readLog(tester)).where((line) => line.contains('analysis')), [
      'info the analysis of games begins {games: 2}',
      'info the analysis of games has ended',
    ]);
  });

  testWidgets('sites say how they have answered', (tester) async {
    await start(tester);
    await readLog(tester);
    final tell = tester.container().read(onAnswerProvider);
    final address = Uri.parse('https://api.chess.com/pub/player/ada');
    tell(address, 200, const Duration(milliseconds: 300));
    tell(address, null, const Duration(seconds: 60));
    await tester.pump(const Duration(seconds: 10));
    expect(postHog.logRequests, isEmpty);
    tell(address, 403, const Duration(milliseconds: 20));
    expect(await takeLog(tester), [
      'info a site has answered {site: chess_com, status: 200, milliseconds: 300}',
      'info a site has not answered {site: chess_com, milliseconds: 60000}',
      'warn a site did not want to answer {site: chess_com, status: 403, milliseconds: 20}',
    ]);
  });

  group('the app itself', () {
    /// As if this page had taken so many milliseconds.
    void showPage(WidgetTester tester, {required int build, int draw = 1}) {
      final drawn = (build + draw) * 1000;
      tester.binding.platformDispatcher.onReportTimings!([
        FrameTiming(
          vsyncStart: 0,
          buildStart: 0,
          buildFinish: build * 1000,
          rasterStart: build * 1000,
          rasterFinish: drawn,
          rasterFinishWallTime: drawn,
        ),
      ]);
    }

    testWidgets('says when it stands still', (tester) async {
      await start(tester);
      await readLog(tester);
      // The first one always takes long.
      showPage(tester, build: 3000);
      showPage(tester, build: 999, draw: 999);
      expect(await takeLog(tester), isEmpty);
      showPage(tester, build: 1500);
      showPage(tester, build: 5, draw: 1000);
      expect(await takeLog(tester), [
        'warn the app stood still {build_milliseconds: 1500, draw_milliseconds: 1}',
        'warn the app stood still {build_milliseconds: 5, draw_milliseconds: 1000}',
      ]);
    });

    testWidgets('says when nobody sees it, and when the memory gets short', (tester) async {
      await start(tester);
      await readLog(tester);
      await tester.changeLifecycle([AppLifecycleState.inactive, AppLifecycleState.hidden]);
      tester.binding.handleMemoryPressure();
      await tester.changeLifecycle([AppLifecycleState.inactive, AppLifecycleState.resumed]);
      expect(await readLog(tester), [
        'info the app is out of sight',
        'info the system is short of memory',
        'info the app is in sight again',
      ]);
    });

    testWidgets('says when it took long to start', (tester) async {
      var now = clock.now();
      await withClock(
        Clock(() => now),
        () => tester.startApp(
          onBoard: false,
          postHog: postHog,
          openGames: () async {
            now = now.add(const Duration(seconds: 12));
            return openTemporaryDatabase();
          },
        ),
      );
      expect((await takeLog(tester)).last, 'warn the app took long to start {milliseconds: 12000}');
    });
  });

  testWidgets('a crash brings along the log of then, but not what was sent before it', (
    tester,
  ) async {
    final crashed = clock.now().subtract(const Duration(hours: 1));
    List<Object> step(int minutesBefore, String words, [Map<String, Object> facts = const {}]) => [
      crashed.subtract(Duration(minutes: minutesBefore)).millisecondsSinceEpoch,
      0,
      words,
      facts,
    ];
    savedTexts['statistics.json'] = _somebody({
      'crashesUntil': crashed.subtract(const Duration(days: 1)).millisecondsSinceEpoch,
      'trail': {
        'version': '1.15.9',
        'session': 'the one before',
        'page': '/board',
        'steps': [
          step(3, '/training'),
          step(2, '/board'),
          step(1, 'the engine has started', {'threads': 2}),
        ],
        'unsent': 2,
      },
    });
    await tester.startApp(
      onBoard: false,
      postHog: postHog,
      crashes: [ErrorReport(type: 'SIGSEGV', isCrash: true, time: crashed)],
    );
    await tester.pump(const Duration(seconds: 10));
    expect(postHog.log, [
      'info /board',
      'info the engine has started {threads: 2}',
      'fatal SIGSEGV',
    ]);
    final part = (postHog.logRequests.single.body['resourceLogs']! as List).single as Map;
    expect(
      FakePostHog.attributesOf((part['resource'] as Map).cast()),
      containsPair('service.version', '1.15.9'),
    );
    final report = postHog.events.singleWhere((event) => event['event'] == r'$exception');
    expect(report['session_id'], 'the one before');
  });

  testWidgets('each visit has a number of its own', (tester) async {
    await start(tester);
    Future<Object?> session() async {
      breakSomething('${clock.now().microsecondsSinceEpoch}');
      await tester.pump(const Duration(seconds: 10));
      final line = postHog.lines.last;
      postHog.clear();
      return FakePostHog.attributesOf(line)['sessionId'];
    }

    final first = await session();
    expect(await session(), first);
    await tester.changeLifecycle([AppLifecycleState.inactive]);
    await tester.pump(const Duration(hours: 1));
    await tester.changeLifecycle([AppLifecycleState.resumed]);
    expect(await session(), isNot(first));
  });

  testWidgets('there is an end to trouble, but an error always gets through', (tester) async {
    await start(tester);
    await readLog(tester);
    final tell = tester.container().read(onAnswerProvider);
    for (var i = 0; i < 50; i++) {
      tell(Uri.parse('https://lichess.org/'), 500, Duration.zero);
    }
    expect(await takeLog(tester), hasLength(Statistics.maxLogs));
    breakSomething('the end');
    expect(await takeLog(tester), hasLength(50 - Statistics.maxLogs + 1));
  });

  testWidgets('PostHog may refuse it, and gets the statistics all the same', (tester) async {
    await start(tester);
    await readLog(tester);
    postHog.logAnswer = (status: 503, text: '', retryAfter: null);
    breakSomething();
    await tester.pump(const Duration(seconds: 10));
    expect(postHog.told, ['error: StateError, something: No element']);
    expect(postHog.log, isEmpty);

    // It waits, also for the next start of the app.
    await tester.pump(const Duration(seconds: 1));
    final saved = jsonDecode(savedTexts['statistics.json']!) as Map<String, Object?>;
    expect(saved['waiting'], isEmpty);
    expect(saved['waitingLogs'], hasLength(1));
    postHog
      ..clear()
      ..logAnswer = null;
    await start(tester);
    expect(await takeLog(tester), ['error StateError: something: No element']);

    // Whatever is wrong with this, it would be so again.
    postHog.logAnswer = (status: 400, text: '', retryAfter: null);
    breakSomething('another thing');
    await tester.pump(const Duration(hours: 2));
    expect(postHog.logRequests, hasLength(1));
  });

  testWidgets('not much of it waits for a connection', (tester) async {
    await start(tester);
    postHog.isOffline = true;
    for (var i = 0; i < 30; i++) {
      if (i == 15) {
        await tester.changeLifecycle([AppLifecycleState.inactive]);
        await tester.pump(const Duration(hours: 1));
        await tester.changeLifecycle([AppLifecycleState.resumed]);
      }
      // Without a place in the code, each of them is another error.
      errors.add(StateError('No element'), null, during: 'number $i');
    }
    await tester.pump(const Duration(seconds: 1));
    final saved = jsonDecode(savedTexts['statistics.json']!) as Map<String, Object?>;
    expect(saved['waitingLogs'], hasLength(Outbox.maxLogs));
  });

  testWidgets('there is none if the user has switched it off', (tester) async {
    storePreferences({PreferenceKey.countsUse.storageKey: 'off'});
    await start(tester);
    tester.container().read(onAnswerProvider)(
      Uri.parse('https://lichess.org/'),
      500,
      Duration.zero,
    );
    breakSomething();
    await tester.pump(const Duration(minutes: 1));
    expect(postHog.logRequests, isEmpty);
    expect(savedTexts['statistics.json'], isEmpty);
  });
}
