import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/move_judge.dart';

import '../support/chess.dart';
import '../support/engine.dart';

EngineTask _task(Game game, {int lines = 1, int? depth = 10}) => EngineTask(
  start: game.start.position,
  moves: game.moves.map((node) => node.move),
  position: game.position,
  lines: lines,
  depth: depth,
);

class _SilentEngine extends FakeEngine {
  @override
  void send(String command) => commands.add(command);
}

final _throwsEngineException = throwsA(isA<EngineException>());

void main() {
  late FakeEngine fake;
  late Engine engine;

  setUp(() async {
    fake = FakeEngine();
    engine = await Engine.start(() async => fake, threads: 2, memory: 64);
  });

  test('gets its settings before anything else', () {
    expect(fake.commands, [
      'uci',
      'setoption name Threads value 2',
      'setoption name Hash value 64',
      'setoption name UCI_Chess960 value true',
      'isready',
    ]);
  });

  test('is told the position, how it came about, and how far to look', () async {
    final game = Game().playAll(['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'f8c5', 'e1g1']);
    fake.commands.clear();
    engine.analyse(_task(game, lines: 3, depth: 18)).listen(null);
    expect(fake.commands, [
      'setoption name MultiPV value 3',
      'position fen rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1 '
          'moves e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 e1h1',
      'go depth 18',
    ]);
  });

  test('chooses a move with the skill it is given, and forgets about it afterwards', () async {
    fake.commands.clear();
    EngineTask task({required int skill}) => EngineTask(
      start: Game().start.position,
      moves: const [],
      position: Game().position,
      lines: 1,
      depth: 5,
      time: const Duration(milliseconds: 300),
      skill: skill,
    );
    final choice = engine.choose(task(skill: 3));
    expect(fake.commands.last, 'go depth 5 movetime 300');
    fake
      ..report(5, ['cp 30 pv e2e4'])
      ..finish('d2d4 ponder d7d5');
    expect(await choice, move('d2d4'));
    engine.analyse(_task(Game())).listen(null);
    expect(fake.commands.where((command) => command.contains('Skill')), [
      'setoption name Skill Level value 3',
      'setoption name Skill Level value 20',
    ]);
  });

  test('says in the end what it thinks, and nothing if something else comes in between', () async {
    final first = engine.evaluate(_task(Game()));
    fake.report(1, ['cp 30 pv e2e4']);
    await pumpEventQueue();
    final next = engine.evaluate(_task(Game().playAll(['e2e4'])));
    expect(await first, isNull);
    fake
      ..report(9, ['cp 10 pv c7c5'])
      ..report(10, ['cp 20 pv e7e5'])
      ..finish('e7e5');
    expect((await next)!.depth, 10);
  });

  test('a move is not judged by what it had thought when something else came in between', () async {
    final verdict = judgeMove(
      Game().playAll(['d2d4']),
      before: AnalysedPosition(const PawnScore(30), [move('e2e4')]),
      depth: 12,
      engine: engine,
    );
    fake.report(1, ['cp 400 pv e7e5']);
    await pumpEventQueue();
    engine.analyse(_task(Game())).listen(null);
    expect(await verdict, isNull);
  });

  test('chooses nothing if something else comes in between, or if it breaks down', () async {
    final choice = engine.choose(_task(Game()));
    final next = engine.choose(_task(Game().playAll(['e2e4'])));
    expect(await choice, isNull);
    fake.die();
    await expectLater(next, _throwsEngineException);
  });

  test('reports a depth once all its lines are there', () async {
    final results = <Evaluation>[];
    engine.analyse(_task(Game(), lines: 2)).listen(results.add);
    fake.say('info depth 5 multipv 1 score cp 30 pv e2e4');
    await pumpEventQueue();
    expect(results, isEmpty);
    fake.say('info depth 5 multipv 2 score cp 20 pv d2d4');
    fake.say('info depth 6 multipv 1 score cp 35 upperbound pv e2e4');
    await pumpEventQueue();
    expect(results.single.depth, 5);
    expect(results.single.lines.map((line) => line.score), const [PawnScore(30), PawnScore(20)]);
  });

  test('does not wait for more lines than there are moves', () async {
    // The king has a single square to go to.
    final game = gameFrom('7k/8/8/8/8/8/1r6/K7 w - - 0 1');
    expect(game.position.legalMoves.values.expand((squares) => squares.squares), hasLength(1));
    final results = engine.analyse(_task(game, lines: 3)).toList();
    fake
      ..report(1, ['cp -500 pv a1b2'])
      ..finish();
    expect(await results, hasLength(1));
  });

  test('looks at the next position when it has stopped with the last', () async {
    final first = <Evaluation>[];
    final second = <Evaluation>[];
    fake.isObedient = false;
    var firstIsDone = false;
    engine.analyse(_task(Game())).listen(first.add, onDone: () => firstIsDone = true);
    engine.analyse(_task(Game().playAll(['e2e4']))).listen(second.add);
    expect(fake.commands.last, 'stop');

    // This is still about the first position.
    fake.report(9, ['cp 30 pv e2e4']);
    await pumpEventQueue();
    expect([...first, ...second], isEmpty);

    fake.finish();
    await pumpEventQueue();
    expect(firstIsDone, isTrue);
    expect(fake.position, endsWith('moves e2e4'));
    fake.report(4, ['cp 30 pv e7e5']);
    await pumpEventQueue();
    expect(second.single.best.score, const PawnScore(-30));
  });

  test('skips positions that nobody waits for any more', () async {
    fake.isObedient = false;
    engine.analyse(_task(Game())).listen(null);
    engine.analyse(_task(Game().playAll(['e2e4']))).listen(null);
    final last = engine.analyse(_task(Game().playAll(['d2d4']))).listen(null);
    expect(fake.commands.where((command) => command == 'stop'), hasLength(1));
    fake.finish();
    await pumpEventQueue();
    expect(fake.position, endsWith('moves d2d4'));

    fake.isObedient = true;
    await last.cancel();
    await pumpEventQueue();
    expect(fake.commands.last, 'stop');
    expect(fake.isSearching, isFalse);
  });

  test('works in the background when there is nothing else to do', () async {
    final background = <int>[];
    final front = <int>[];
    var isDone = false;
    engine
        .analyse(_task(Game()), inBackground: true)
        .listen((it) => background.add(it.depth), onDone: () => isDone = true);
    fake.report(4, ['cp 30 pv e2e4']);
    await pumpEventQueue();
    expect(background, [4]);

    // Something else comes in between.
    engine.analyse(_task(Game().playAll(['e2e4']))).listen((it) => front.add(it.depth));
    await pumpEventQueue();
    expect(fake.position, endsWith('moves e2e4'));
    fake
      ..report(7, ['cp 30 pv e7e5'])
      ..finish();
    await pumpEventQueue();
    expect(front, [7]);
    expect(isDone, isFalse);

    // And the work goes on.
    expect(fake.position, isNot(contains('moves')));
    expect(fake.isSearching, isTrue);
    fake
      ..report(12, ['cp 30 pv e2e4'])
      ..finish();
    await pumpEventQueue();
    expect(background, [4, 12]);
    expect(isDone, isTrue);
    expect(fake.isSearching, isFalse);
  });

  test('waits with the background until the front is done, and can forget about it', () async {
    engine.analyse(_task(Game())).listen(null);
    final waiting = engine
        .analyse(_task(Game().playAll(['e2e4'])), inBackground: true)
        .listen(null);
    await pumpEventQueue();
    expect(fake.position, isNot(contains('moves')));
    await waiting.cancel();
    fake.finish();
    await pumpEventQueue();
    expect(fake.isSearching, isFalse);
  });

  test('the newest background task comes first, and the others go on after it', () async {
    final first = <int>[];
    var firstIsDone = false;
    engine
        .analyse(_task(Game()), inBackground: true)
        .listen((it) => first.add(it.depth), onDone: () => firstIsDone = true);
    var secondIsDone = false;
    engine
        .analyse(_task(Game().playAll(['e2e4'])), inBackground: true)
        .listen(null, onDone: () => secondIsDone = true);
    await pumpEventQueue();
    expect(fake.position, endsWith('moves e2e4'));
    fake.finish();
    await pumpEventQueue();
    expect((firstIsDone, secondIsDone), (false, true));
    expect(fake.position, isNot(contains('moves')));
    fake
      ..report(12, ['cp 20 pv e2e4', 'cp 10 pv d2d4', 'cp 5 pv g1f3'])
      ..finish();
    await pumpEventQueue();
    expect(firstIsDone, isTrue);
    expect(first, [12]);
    expect(fake.isSearching, isFalse);
  });

  test('background tasks that still wait do not disturb what is in front', () async {
    engine.analyse(_task(Game())).listen(null);
    engine.analyse(_task(Game().playAll(['e2e4'])), inBackground: true).listen(null);
    final newest = engine.analyse(_task(Game().playAll(['d2d4'])), inBackground: true).listen(null);
    await pumpEventQueue();
    expect(fake.commands, isNot(contains('stop')));
    // Nobody waits for the newest any more, so the other one is next.
    await newest.cancel();
    fake.finish();
    await pumpEventQueue();
    expect(fake.position, endsWith('moves e2e4'));
  });

  test('all background tasks hear of it when the engine breaks down', () async {
    final failed = <String>[];
    for (final uci in ['e2e4', 'd2d4']) {
      engine
          .analyse(_task(Game().playAll([uci])), inBackground: true)
          .listen(null, onError: (_) => failed.add(uci));
    }
    await pumpEventQueue();
    fake.die();
    await pumpEventQueue();
    expect(failed, unorderedEquals(['e2e4', 'd2d4']));
  });

  test('tells when the engine breaks down', () async {
    final results = engine.analyse(_task(Game())).toList();
    final expectation = expectLater(results, _throwsEngineException);
    fake.die();
    await expectation;
    await expectLater(engine.analyse(_task(Game())).toList(), _throwsEngineException);
  });

  test('tells when the engine does not start', () async {
    final broken = FakeEngine()..die();
    await expectLater(
      Engine.start(() async => broken, threads: 1, memory: 16),
      _throwsEngineException,
    );
    expect(broken.isClosed, isTrue);
  });

  testWidgets('gives up on an engine that never answers', (tester) async {
    final silent = _SilentEngine();
    Object? error;
    Engine.start(
      () async => silent,
      threads: 1,
      memory: 16,
    ).then<void>((_) {}, onError: (Object it) => error = it).ignore();
    await tester.pump(const Duration(seconds: 19));
    expect(error, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(error, isA<EngineException>());
    expect('$error', contains('uciok'));
    expect(silent.isClosed, isTrue);
  });

  test('ends quietly when it is closed', () async {
    final results = engine.analyse(_task(Game())).toList();
    await engine.close();
    expect(await results, isEmpty);
    expect(fake.isClosed, isTrue);
  });

  test('leaves something of the processor for the app', () {
    expect(EnginePower.values.map((power) => power.threads(8)), [1, 4, 7]);
    expect(EnginePower.values.map((power) => power.threads(1)), [1, 1, 1]);
    expect(EnginePower.memory(8, isPhone: false), 128);
    expect(EnginePower.memory(64, isPhone: false), 256);
    expect(EnginePower.memory(4, isPhone: true), 64);
  });
}
