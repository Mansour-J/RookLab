import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/move_judge.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/app.dart' show storePreferences;
import '../support/chess.dart';
import '../support/downloads.dart';
import '../support/engine.dart';

void main() {
  late FakeDownloads downloads;
  late ProviderContainer container;
  late Future<EngineConnection> Function() connect;
  FakeEngine? fake;

  Future<void> open({bool hasEngine = true}) async {
    fake = null;
    connect = () async => fake = FakeEngine();
    storePreferences({});
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
    downloads = FakeDownloads({if (hasEngine) Download.stockfish});
    container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(await openPreferences()),
        downloadStoreProvider.overrideWithValue(downloads),
        engineConnectorProvider.overrideWithValue(() => connect()),
      ],
    );
    addTearDown(container.dispose);
  }

  /// Judges the first move of a game in which the engine would play another one.
  Future<Verdict?> judge(String played, {bool Function()? isNeeded}) async {
    final verdict = container
        .read(moveJudgeProvider)
        .judge(
          Game().playAll([played]),
          before: AnalysedPosition(const PawnScore(30), [move('e2e4')]),
          depth: 12,
          isNeeded: isNeeded ?? () => true,
        );
    await pumpEventQueue();
    return verdict;
  }

  /// What the engine says from the side of Black, who moves next.
  Future<void> answer(int points) async {
    fake!
      ..report(12, ['cp $points pv e7e5'])
      ..finish();
    await pumpEventQueue();
  }

  test('asks the engine about a move that it would not have played, and lets go of it', () async {
    await open();
    for (final (points, verdict) in [(-20, Verdict.good), (400, Verdict.wrong)]) {
      final judged = expectLater(judge('d2d4'), completion(verdict));
      await pumpEventQueue();
      expect(fake!.go, 'go depth 12');
      await answer(points);
      await judged;
      await pumpEventQueue();
      expect(fake!.isClosed, isTrue);
    }
  });

  test('without the engine only its first choice counts, and nobody is asked twice', () async {
    await open(hasEngine: false);
    final first = expectLater(judge('d2d4'), completion(Verdict.wrong));
    await pumpEventQueue();
    expect(container.read(wantedDownloadsProvider), {Download.stockfish});
    container.read(wantedDownloadsProvider.notifier).refuse({Download.stockfish});
    await first;
    expect(await judge('d2d4'), Verdict.wrong);
    expect(await judge('e2e4'), Verdict.best);
    expect(container.read(wantedDownloadsProvider), isEmpty);
    expect(fake, isNull);

    // They may download it later all the same.
    container.read(downloadsProvider.notifier).start(Download.stockfish);
    downloads.finish(Download.stockfish);
    await pumpEventQueue();
    final later = expectLater(judge('d2d4'), completion(Verdict.good));
    await pumpEventQueue();
    await answer(-20);
    await later;
  });

  test('does without an engine that does not start', () async {
    await open();
    connect = () async => throw Exception('No engine');
    expect(await judge('d2d4'), Verdict.wrong);
    expect(await judge('e2e4'), Verdict.best);
  });

  test('does without an engine that breaks down', () async {
    await open();
    final judged = expectLater(judge('d2d4'), completion(Verdict.wrong));
    await pumpEventQueue();
    fake!.die();
    await judged;
  });

  test('asks again if something else came in between', () async {
    await open();
    final judged = expectLater(judge('d2d4'), completion(Verdict.good));
    await pumpEventQueue();
    final engine = await container.read(engineProvider.future);
    final other = Game();
    engine
        .analyse(
          EngineTask(
            start: other.start.position,
            moves: const [],
            position: other.position,
            lines: 1,
            depth: 9,
          ),
        )
        .listen(null);
    await pumpEventQueue();
    expect(fake!.position, endsWith('moves d2d4'));
    await answer(-20);
    await judged;
  });

  test('says nothing once nobody waits for it', () async {
    await open();
    var isNeeded = true;
    final judged = expectLater(judge('d2d4', isNeeded: () => isNeeded), completion(isNull));
    isNeeded = false;
    await judged;
    expect(fake?.isSearching ?? false, isFalse);
  });
}
