import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/studies/solution.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/app.dart';
import '../support/downloads.dart';
import '../support/engine.dart';

/// An engine that answers at once. It says what it knows of a position, by the moves that were played.
class _Answers extends FakeEngine {
  _Answers(this.known);

  final Map<String, List<String>> known;

  @override
  void send(String command) {
    super.send(command);
    if (!command.startsWith('go')) return;
    final moves = position.split(' moves ').elementAtOrNull(1) ?? '';
    final lines = known[moves]!;
    if (lines.isEmpty) return;
    final count = int.parse(commands.lastWhere((it) => it.contains('MultiPV')).split(' ').last);
    report(18, lines.take(count).toList());
    finish(lines.first.split(' pv ').last.split(' ').first);
  }
}

void main() {
  late _Answers engine;
  late ProviderContainer container;

  Future<void> start(Map<String, List<String>> known) async {
    engine = _Answers(known);
    storePreferences({});
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
    container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(await openPreferences()),
        builtInProvider.overrideWithValue(const {Download.stockfish}),
        downloadStoreProvider.overrideWithValue(FakeDownloads()),
        engineConnectorProvider.overrideWithValue(() async => engine),
      ],
    );
    addTearDown(container.dispose);
  }

  Future<String> solve(
    Game game, {
    int answers = 1,
    int length = 4,
    Completer<void>? stop,
    void Function(int positions)? onProgress,
  }) async {
    final solved = await container
        .read(solverProvider)
        .solve(
          game,
          (depth: 18, answers: answers, length: length),
          onProgress: onProgress ?? (_) {},
          stop: stop ?? Completer(),
        );
    expect(solved.path, game.path);
    return writePgn(solved).split('\n\n').last.trim();
  }

  // The king has one move, and then there is a mate.
  Game mateInTwo() => readGame('7k/8/5K2/8/8/8/8/6R1 w - - 0 1').game;

  test('goes on until the mate, and no further', () async {
    await start({
      '': ['mate 2 pv f6f7 h8h7 g1h1'],
      'f6f7': ['mate -1 pv h8h7 g1h1'],
      'f6f7 h8h7': ['mate 1 pv g1h1'],
    });
    final progress = <int>[];
    expect(await solve(mateInTwo(), onProgress: progress.add), '1. Kf7 Kh7 2. Rh1# 1-0');
    expect(progress, [1, 2, 3]);
  });

  test('follows the answers that are about as good, and keeps what was there', () async {
    await start({
      'e2e4': ['cp 30 pv d2d4'],
      'e2e4 e7e5': ['cp 30 pv g1f3'],
      'e2e4 e7e5 g1f3': ['cp -30 pv b8c6', 'cp -40 pv g8f6', 'cp -500 pv f7f6'],
      'e2e4 e7e5 g1f3 b8c6': ['cp 30 pv f1b5'],
      'e2e4 e7e5 g1f3 g8f6': ['cp 40 pv f3e5'],
    });
    final game = readGame('1. e4 e5 2. Bc4 *').game.goAlong([0, 0]);
    expect(
      await solve(game, answers: 3, length: 2),
      '1. e4 e5 2. Bc4 ( 2. Nf3 Nc6 ( 2... Nf6 3. Nxe5 ) 3. Bb5 ) *',
    );
  });

  test('stops when nobody wants it any more, with what it has', () async {
    await start({
      '': ['mate 2 pv f6f7 h8h7 g1h1'],
      'f6f7': ['mate -1 pv h8h7 g1h1'],
    });
    final stop = Completer<void>();
    expect(
      await solve(
        mateInTwo(),
        stop: stop,
        onProgress: (positions) => positions == 2 ? stop.complete() : null,
      ),
      '1. Kf7 Kh7 *',
    );
  });

  test('does not wait for an engine that is still thinking when it is stopped', () async {
    await start({
      '': ['mate 2 pv f6f7 h8h7 g1h1'],
      // It thinks about this one until it is told to stop.
      'f6f7': [],
    });
    final stop = Completer<void>();
    final solution = solve(mateInTwo(), stop: stop);
    await pumpEventQueue();
    expect(engine.isSearching, isTrue);
    stop.complete();
    expect(await solution, '1. Kf7 *');
    expect(engine.commands.last, 'stop');
  });

  test('asks again when something else has come in between', () async {
    final known = {
      '': ['mate 2 pv f6f7 h8h7 g1h1'],
      'f6f7': <String>[],
      'f6f7 h8h7': ['mate 1 pv g1h1'],
      'e2e4': ['cp -30 pv e7e5'],
    };
    await start(known);
    final solution = solve(mateInTwo());
    await pumpEventQueue();
    expect(engine.position, endsWith('moves f6f7'));

    known['f6f7'] = ['mate -1 pv h8h7 g1h1'];
    final game = Game().play(NormalMove.fromUci('e2e4'));
    final other = await (await container.read(engineProvider.future)).evaluate(
      EngineTask.analysis(
        const EngineLimit(depth: 18),
        start: game.start.position,
        moves: game.moves.map((node) => node.move),
        position: game.position,
        lines: 1,
      ),
    );
    expect(other?.best.moves.first.uci, 'e7e5');
    expect(await solution, '1. Kf7 Kh7 2. Rh1# 1-0');
  });

  test('has nothing to add to a game that is over', () async {
    await start({});
    final game = readGame('7k/8/5K2/8/8/8/8/6R1 w - - 0 1').game;
    final over = [
      'f6f7',
      'h8h7',
      'g1h1',
    ].fold(game, (game, move) => game.play(NormalMove.fromUci(move)));
    expect(await solve(over), contains('Rh1#'));
  });
}
