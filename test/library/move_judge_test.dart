import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/engine/engine_limit.dart';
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
  Future<Verdict?> judge(
    String played, {
    Game? game,
    Score before = const PawnScore(30),
    String best = 'e2e4',
    EngineLimit limit = const EngineLimit(depth: 12),
    bool Function()? isNeeded,
  }) async {
    final verdict = container
        .read(moveJudgeProvider)
        .judge(
          (game ?? Game()).playAll([played]),
          before: AnalysedPosition(before, [move(best)]),
          limit: limit,
          isNeeded: isNeeded ?? () => true,
        );
    await pumpEventQueue();
    return verdict;
  }

  /// What the engine says from the side of Black, who moves next.
  Future<void> answer(int points, {int depth = 12, String pv = 'e7e5'}) async {
    fake!
      ..report(depth, ['cp $points pv $pv'])
      ..finish();
    await pumpEventQueue();
  }

  test('asks the engine about a move that it would not have played, and lets go of it', () async {
    await open();
    for (final (points, verdict) in [(-20, Verdict.good), (400, Verdict.wrong)]) {
      final judged = expectLater(judge('d2d4'), completion(verdict));
      await pumpEventQueue();
      // However deep the analysis was, nobody wants to wait for long now.
      expect(fake!.go, 'go depth 12 movetime 5000');
      await answer(points);
      await judged;
      await pumpEventQueue();
      expect(fake!.isClosed, isTrue);
    }
  });

  group('gives the best move the same chance, if the analysis may have seen more', () {
    for (final (name, limit) in const [
      ('after nodes', EngineLimit(nodes: 5000000)),
      ('after some time', EngineLimit(time: Duration(seconds: 30))),
      ('while saving power', EngineLimit(depth: 12, time: Duration(seconds: 5))),
    ]) {
      test(name, () async {
        await open();
        // It thinks less of both moves now, so the other one was not worse after all.
        var judged = expectLater(judge('d2d4', limit: limit), completion(Verdict.good));
        await pumpEventQueue();
        expect(fake!.position, endsWith('moves d2d4'));
        expect(fake!.go, contains('movetime 5000'));
        await answer(60);
        expect(fake!.position, endsWith('moves e2e4'));
        await answer(50);
        await judged;

        // The best move is much better now too.
        judged = expectLater(judge('g2g4', limit: limit), completion(Verdict.wrong));
        await pumpEventQueue();
        await answer(200);
        await answer(-20);
        await judged;

        // One look is enough for a move that holds what the analysis promised.
        judged = expectLater(judge('d2d4', limit: limit), completion(Verdict.good));
        await pumpEventQueue();
        await answer(-20);
        await judged;
      });
    }

    test('when five seconds are not enough for the depth', () async {
      await open();
      final judged = expectLater(
        judge('d2d4', limit: const EngineLimit(depth: 30)),
        completion(Verdict.good),
      );
      await pumpEventQueue();
      await answer(60, depth: 22);
      expect(fake!.position, endsWith('moves e2e4'));
      await answer(50, depth: 21);
      await judged;
    });

    test('when the analysis had tablebases', () async {
      await open();
      final game = gameFrom('8/8/8/4k3/8/8/8/KQ6 w - - 0 1');
      Future<void> tryMove(String played, Verdict verdict, {required int points}) async {
        final judged = expectLater(
          judge(played, game: game, before: const PawnScore(19981), best: 'b1b5'),
          completion(verdict),
        );
        await pumpEventQueue();
        await answer(points, pv: 'e5d6');
        expect(fake!.position, endsWith('moves b1b5'));
        // Without them, the engine is sure of nothing.
        await answer(-520, pv: 'e5d6');
        await judged;
      }

      await tryMove('b1c2', Verdict.good, points: -500);
      await tryMove('b1b8', Verdict.wrong, points: 0);
    });

    test('but not if the best move ends the game', () async {
      await open();
      final judged = expectLater(
        judge(
          'a1a7',
          game: gameFrom('6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1'),
          before: const MateScore(Side.white, 1),
          best: 'a1a8',
          limit: const EngineLimit(nodes: 100000),
        ),
        completion(Verdict.wrong),
      );
      await pumpEventQueue();
      await answer(100, pv: 'g7g6');
      await judged;
    });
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
    // Whatever it was, it gets its answer first.
    expect(fake!.position, isNot(contains('moves')));
    await answer(20);
    expect(fake!.position, endsWith('moves d2d4'));
    await answer(-20);
    await judged;
  });

  test('two that wait at the same time both get an answer', () async {
    await open();
    int asked() => fake!.commands.where((it) => it.startsWith('go')).length;
    final first = expectLater(judge('d2d4'), completion(Verdict.good));
    final second = expectLater(judge('g2g4'), completion(Verdict.wrong));
    for (var i = 0; i < 10; i++) {
      await pumpEventQueue();
    }
    expect(fake!.position, endsWith('moves g2g4'));
    expect(asked(), 2, reason: 'they do not interrupt each other again and again');
    await answer(400);
    await second;
    expect(fake!.position, endsWith('moves d2d4'));
    await answer(-20);
    await first;
    expect(asked(), 3);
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
