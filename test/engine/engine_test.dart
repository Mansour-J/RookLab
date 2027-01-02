import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/move_judge.dart';

import '../support/chess.dart';
import '../support/engine.dart';

EngineTask _task(Game game, {int lines = 1, int? depth = 10, int skill = EngineTask.fullSkill}) =>
    EngineTask(
      start: game.start.position,
      moves: game.moves.map((node) => node.move),
      position: game.position,
      lines: lines,
      depth: depth,
      skill: skill,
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

  test('never hears of a position with too many pieces, and goes on with others', () async {
    final impossible = _task(gameFrom('4k3/8/8/8/8/P7/PPPPPPPP/4K3 w - - 0 1'));
    fake.commands.clear();
    final refusal = throwsA(isA<ImpossiblePosition>());
    await expectLater(engine.evaluate(impossible), refusal);
    await expectLater(engine.choose(impossible), refusal);
    await expectLater(engine.analyse(impossible, inBackground: true).toList(), refusal);
    expect(fake.commands, isEmpty);

    final choice = engine.choose(_task(Game()));
    fake.finish('d2d4');
    expect((await choice)?.uci, 'd2d4');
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

  test('stops when nobody wants to know any more what it thinks', () async {
    final enough = Completer<void>();
    final evaluation = engine.evaluate(_task(Game()), until: enough.future);
    fake.report(9, ['cp 30 pv e2e4']);
    await pumpEventQueue();
    expect(fake.isSearching, isTrue);
    enough.complete();
    expect(await evaluation, isNull);
    expect(fake.commands.last, 'stop');
    expect(fake.isSearching, isFalse);
  });

  test('a move is not judged by what it had thought when something else came in between', () async {
    final verdict = judgeMove(
      Game().playAll(['d2d4']),
      before: AnalysedPosition(const PawnScore(30), [move('e2e4')]),
      limit: const EngineLimit(depth: 12),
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

  test('says when nobody waits in front any more', () async {
    var isFree = false;
    Future<void> wait() async {
      isFree = false;
      unawaited(engine.whenFree().then((_) => isFree = true));
      await pumpEventQueue();
    }

    await wait();
    expect(isFree, isTrue, reason: 'nobody has asked anything yet');
    engine.analyse(_task(Game()), inBackground: true).listen(null, onError: (_) {});
    await wait();
    expect(isFree, isTrue, reason: 'whatever comes first is in front of the background');

    engine.analyse(_task(Game().playAll(['e2e4']))).listen(null);
    await wait();
    expect(isFree, isFalse);
    // The next one takes its place, and is in front too.
    engine.analyse(_task(Game().playAll(['d2d4']))).listen(null);
    await pumpEventQueue();
    expect((fake.position.split(' ').last, isFree), ('d2d4', false));
    fake.finish();
    await pumpEventQueue();
    expect(isFree, isTrue);

    // Nobody listens any more, but it has not stopped yet.
    fake.isObedient = false;
    final search = engine.analyse(_task(Game().playAll(['c2c4']))).listen(null);
    await pumpEventQueue();
    fake.finish();
    await pumpEventQueue();
    expect(fake.position, endsWith('c2c4'));
    await wait();
    await search.cancel();
    await pumpEventQueue();
    expect(isFree, isFalse);
    fake.finish();
    await pumpEventQueue();
    expect(isFree, isTrue);

    for (final end in [fake.die, engine.close]) {
      engine.analyse(_task(Game().playAll(['c2c4']))).listen(null, onError: (_) {});
      await wait();
      end();
      await pumpEventQueue();
      expect(isFree, isTrue, reason: 'nobody waits for an engine that is gone');
    }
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

  group('says why the engine has broken down', () {
    test('once, and whoever has asked it something', () async {
      final reasons = <String>[];
      final fake = FakeEngine();
      final engine = await Engine.start(
        () async => fake,
        threads: 1,
        memory: 16,
        onFailure: (reason) => reasons.add(reason.message),
      );
      final results = engine.analyse(_task(Game())).toList();
      fake.die(-1073741795);
      const reason = 'It ended unexpectedly, with the code -1073741795';
      await expectLater(
        results,
        throwsA(isA<EngineException>().having((it) => it.message, 'message', reason)),
      );
      expect(reasons, [reason]);
    });

    test('but not when it was closed', () async {
      final fake = FakeEngine();
      final engine = await Engine.start(
        () async => fake,
        threads: 1,
        memory: 16,
        onFailure: (reason) => fail('$reason'),
      );
      await engine.close();
      await pumpEventQueue();
      expect(fake.isClosed, isTrue);
    });

    test('while it starts, to whoever starts it', () async {
      final broken = FakeEngine()..die(5);
      await expectLater(
        Engine.start(
          () async => broken,
          threads: 1,
          memory: 16,
          onFailure: (reason) => fail('$reason'),
        ),
        throwsA(
          isA<EngineException>().having(
            (it) => it.message,
            'message',
            'It ended while starting, with the code 5',
          ),
        ),
      );
    });

    test('which a real program says with a number', () async {
      // The program that runs the tests ends with an error if nobody says which.
      final connection = await ProcessConnection.open(File(Platform.resolvedExecutable));
      await expectLater(
        connection.lines,
        emitsThrough(
          emitsError(
            isA<EngineCrash>()
                .having((it) => it.code, 'code', isNot(0))
                .having((it) => '$it', 'words', startsWith('EngineCrash: ')),
          ),
        ),
      );
    });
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

  test('looks at positions for as long as it is told', () async {
    fake.commands.clear();
    for (final limit in const [
      EngineLimit(nodes: 500000),
      EngineLimit(depth: 20, time: Duration(seconds: 5), nodes: 500000),
      EngineLimit.none,
    ]) {
      final task = EngineTask.analysis(
        limit,
        start: Game().start.position,
        moves: const [],
        position: Game().position,
        lines: 1,
      );
      engine.analyse(task).listen(null);
      await pumpEventQueue();
    }
    expect(fake.commands.where((command) => command.startsWith('go')), [
      'go nodes 500000',
      'go depth 20 movetime 5000 nodes 500000',
      'go infinite',
    ]);
  });

  group('on a phone, where it does not always say what can be set', () {
    test('it gets all its settings', () async {
      fake = FakeEngine(listsOptions: false);
      engine = await Engine.start(() async => fake, threads: 2, memory: 64);
      expect(fake.commands, [
        'uci',
        'setoption name Threads value 2',
        'setoption name Hash value 64',
        'setoption name UCI_Chess960 value true',
        'isready',
      ]);

      // It compares moves, and is told that the king takes the rook to castle.
      final game = Game().playAll(['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1c4', 'f8c5', 'e1h1']);
      final results = engine.analyse(_task(game, lines: 3)).toList();
      expect(fake.commands, contains('setoption name MultiPV value 3'));
      expect(fake.position, endsWith('f8c5 e1h1'));
      fake
        ..report(8, ['cp 20 pv g8f6', 'cp 10 pv d7d6', 'cp 5 pv a7a6'])
        ..finish('g8f6');
      expect((await results).single.lines, hasLength(3));

      engine.choose(_task(game, skill: 3)).ignore();
      expect(fake.commands, contains('setoption name Skill Level value 3'));
    });
  });

  test('does not go on without something that it was told', () async {
    fake = FakeEngine(options: [...stockfishOptions]..removeWhere((it) => it.startsWith('Hash')));
    await expectLater(
      Engine.start(() async => fake, threads: 2, memory: 64),
      _throwsEngineException,
    );
    expect(fake.isClosed, isTrue);

    fake = FakeEngine(options: [...stockfishOptions]..removeWhere((it) => it.startsWith('Skill')));
    engine = await Engine.start(() async => fake, threads: 2, memory: 64);
    await expectLater(engine.choose(_task(Game(), skill: 3)), _throwsEngineException);
  });

  group('with tablebases', () {
    final game = gameFrom('8/8/8/4k3/8/8/8/KQ6 w - - 0 1');

    EngineTask analysis() => EngineTask.analysis(
      const EngineLimit(depth: 10),
      start: game.start.position,
      moves: const [],
      position: game.position,
      lines: 1,
    );

    test('looks into them to analyse, and leaves everybody else alone', () async {
      fake = FakeEngine();
      engine = await Engine.start(() async => fake, threads: 2, memory: 64, tables: 'D:/tables');
      expect(fake.commands, contains('setoption name SyzygyPath value D:/tables'));
      expect(engine.tables, 'D:/tables');

      fake.commands.clear();
      engine.analyse(analysis()).listen(null);
      expect(fake.commands.where((command) => command.contains('Syzygy')), isEmpty);
      // A bot is as strong as it was before.
      engine.choose(_task(game)).ignore();
      await pumpEventQueue();
      expect(fake.commands, contains('setoption name SyzygyProbeLimit value 0'));
      fake.commands.clear();
      engine.analyse(analysis()).listen(null);
      await pumpEventQueue();
      expect(fake.commands, contains('setoption name SyzygyProbeLimit value 7'));
    });

    test('says nothing about them when there are none', () async {
      engine.analyse(analysis()).listen(null);
      engine.analyse(_task(game)).listen(null);
      await pumpEventQueue();
      expect(fake.commands.where((command) => command.contains('Syzygy')), isEmpty);
    });
  });

  group('one that is not Stockfish', () {
    Future<void> start(List<String> options, {String? name = 'Some engine 2.0'}) async {
      fake = FakeEngine(name: name, options: options);
      engine = await Engine.start(
        () async => fake,
        threads: 6,
        memory: 512,
        tables: 'D:/tables',
        isTrusted: false,
      );
      // It is watched, and that would go on after the test.
      addTearDown(engine.close);
    }

    EngineTask task(Game game, {int lines = 1, EngineLimit limit = const EngineLimit(depth: 9)}) =>
        EngineTask.analysis(
          limit,
          start: game.start.position,
          moves: game.moves.map((node) => node.move),
          position: game.position,
          lines: lines,
        );

    test('gets only what it says it knows', () async {
      await start(const []);
      expect(fake.commands, ['uci', 'isready']);
      expect((engine.name, engine.mostLines, engine.knowsChess960), ('Some engine 2.0', 1, false));
      engine.choose(_task(Game())).ignore();
      expect(fake.commands.where((command) => command.startsWith('setoption')), isEmpty);
    });

    test('gets no more than it can take, in its own spelling', () async {
      await start([
        'threads type spin default 1 min 1 max 4',
        'hash type spin default 32 min 1 max 256',
        'MultiPV type spin default 1 min 1 max 2',
      ]);
      expect(fake.commands, [
        'uci',
        'setoption name threads value 4',
        'setoption name hash value 256',
        'isready',
      ]);
      expect(engine.mostLines, 2);

      // Two lines are all that it has to say, although three were asked for.
      final results = engine.analyse(task(Game(), lines: 3)).toList();
      expect(fake.commands, contains('setoption name MultiPV value 2'));
      fake
        ..report(9, ['cp 30 pv e2e4', 'cp 20 pv d2d4'])
        ..finish('e2e4');
      expect((await results).single.lines, hasLength(2));
    });

    test('keeps the number of threads that it chooses by itself', () async {
      await start([
        'Threads type spin default 0 min 0 max 128',
        'UCI_Chess960 type check default false',
      ]);
      expect(fake.commands, ['uci', 'setoption name UCI_Chess960 value true', 'isready']);
      expect(engine.knowsChess960, isTrue);
    });

    test('is told about castling, and may answer, in the usual way', () async {
      await start(const []);
      final game = Game().playAll([
        ...['e2e4', 'e7e5', 'g1f3', 'g8f6', 'f1c4', 'f8c5', 'e1g1'],
      ]);
      final results = engine.analyse(task(game)).toList();
      expect(fake.position, endsWith('moves e2e4 e7e5 g1f3 g8f6 f1c4 f8c5 e1g1'));
      fake
        ..report(9, ['cp 30 pv e8g8 d2d3'])
        ..finish('e8g8');
      // As everywhere else in the app, the king takes the rook.
      expect((await results).single.best.moves, [move('e8h8'), move('d2d3')]);
    });

    test('castling on the other side is told in the usual way too', () async {
      await start(const []);
      final game = gameFrom('4k2r/8/8/8/8/8/8/R3K3 w Qk - 0 1').playAll(['e1c1', 'e8g8', 'c1b1']);
      engine.analyse(task(game)).listen(null);
      expect(fake.position, endsWith('moves e1c1 e8g8 c1b1'));
    });

    test('is not believed when it wants to play what is not possible', () async {
      await start(const []);
      final results = engine.analyse(task(Game()));
      final expectation = expectLater(results.toList(), _throwsEngineException);
      fake
        ..report(8, ['cp 900 pv e2e5'])
        ..report(9, ['cp 900 pv e7e5'])
        ..finish('e2e5');
      await expectation;
    });

    test('is believed up to the first move that is not possible', () async {
      await start(const []);
      final results = engine.analyse(task(Game())).toList();
      fake
        ..report(9, ['cp 30 pv e2e4 e7e5 e4e5'])
        ..finish('e2e4');
      expect((await results).single.best.moves, [move('e2e4'), move('e7e5')]);
    });

    testWidgets('is given up on if it says nothing', (tester) async {
      await start(const []);
      Object? error;
      engine.analyse(task(Game())).listen(null, onError: (Object it) => error = it);
      fake.say('info string I am still thinking');
      await tester.pump(const Duration(seconds: 19));
      expect(error, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(error, isA<EngineException>());
      expect(fake.isClosed, isTrue);
    });

    testWidgets('may think for as long as it likes once it has said something', (tester) async {
      await start(const []);
      final results = <Evaluation>[];
      engine.analyse(task(Game(), limit: EngineLimit.none)).listen(results.add);
      fake.report(1, ['cp 30 pv e2e4']);
      await tester.pump(const Duration(minutes: 10));
      fake.report(30, ['cp 20 pv d2d4']);
      await tester.pump();
      expect(results.map((it) => it.depth), [1, 30]);
      expect(fake.isClosed, isFalse);
      await engine.close();
    });

    testWidgets('is given up on if it does not stop', (tester) async {
      await start(const []);
      fake.isObedient = false;
      final first = engine.analyse(task(Game())).listen(null);
      fake.report(1, ['cp 30 pv e2e4']);
      unawaited(first.cancel());
      Object? error;
      engine
          .analyse(task(Game().playAll(['e2e4'])))
          .listen(null, onError: (Object it) => error = it);
      await tester.pump(const Duration(seconds: 4));
      expect(error, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(error, isA<EngineException>());
      expect(fake.isClosed, isTrue);
    });

    testWidgets('is stopped if it goes on for longer than it may', (tester) async {
      await start(const []);
      var isDone = false;
      final results = <Evaluation>[];
      engine
          .analyse(task(Game(), limit: const EngineLimit(time: Duration(seconds: 3))))
          .listen(results.add, onDone: () => isDone = true);
      fake.report(5, ['cp 30 pv e2e4']);
      await tester.pump(const Duration(seconds: 3));
      expect(isDone, isFalse);
      await tester.pump(const Duration(seconds: 2));
      expect(fake.commands.last, 'stop');
      expect(isDone, isTrue);
      expect(results, hasLength(1));
      expect(fake.isClosed, isFalse);
    });

    testWidgets('takes turns in the background, and does not start again when its time is over', (
      tester,
    ) async {
      await start(const []);
      final done = <String>[];
      final failed = <String>[];
      void look(String uci, EngineLimit limit) => engine
          .analyse(task(Game().playAll([uci]), limit: limit), inBackground: true)
          .listen(null, onError: (_) => failed.add(uci), onDone: () => done.add(uci));
      look('e2e4', const EngineLimit(nodes: 50000));
      look('d2d4', const EngineLimit(time: Duration(seconds: 3)));
      await tester.pump();
      expect(fake.position, endsWith('moves d2d4'));
      expect(fake.go, 'go movetime 3000');
      fake.report(5, ['cp 30 pv e7e5']);
      await tester.pump(const Duration(seconds: 3));
      expect(done, isEmpty);
      await tester.pump(const Duration(seconds: 2));
      expect(done, ['d2d4']);
      expect(fake.position, endsWith('moves e2e4'));
      expect(fake.go, 'go nodes 50000');

      // Something in front comes in between, and then it has to answer in time once more.
      unawaited(engine.evaluate(task(Game())));
      await tester.pump();
      fake
        ..report(9, ['cp 30 pv e2e4'])
        ..finish('e2e4');
      await tester.pump();
      expect(fake.position, endsWith('moves e2e4'));
      await tester.pump(const Duration(seconds: 19));
      expect(failed, isEmpty);
      await tester.pump(const Duration(seconds: 2));
      expect(failed, ['e2e4']);
      expect(fake.isClosed, isTrue);
    });

    test('may say the only move there is without having thought', () async {
      await start(const []);
      final forced = gameFrom('1r5k/8/8/8/8/8/8/K7 w - - 0 1');
      for (final (move, isAllowed) in [('a1a2', true), ('a1b1', false)]) {
        final results = engine.analyse(task(forced)).toList();
        final expectation = expectLater(
          results,
          isAllowed ? completion(isEmpty) : _throwsEngineException,
        );
        fake.finish(move);
        await expectation;
      }
    });

    testWidgets('has more time to get ready', (tester) async {
      fake = _SilentEngine();
      Object? error;
      Engine.start(
        () async => fake,
        threads: 1,
        memory: 16,
        isTrusted: false,
      ).then<void>((_) {}, onError: (Object it) => error = it).ignore();
      await tester.pump();
      fake.say('uciok');
      await tester.pump(const Duration(seconds: 50));
      expect(error, isNull);
      await tester.pump(const Duration(seconds: 11));
      expect('$error', contains('readyok'));
    });
  });

  test('leaves something of the processor for the app', () {
    expect(EnginePower.values.map((power) => power.threads(8)), [1, 4, 7]);
    expect(EnginePower.values.map((power) => power.threads(1)), [1, 1, 1]);
    expect(EnginePower.memory(8, isPhone: false), 128);
    expect(EnginePower.memory(64, isPhone: false), 256);
    expect(EnginePower.memory(4, isPhone: true), 64);
  });
}
