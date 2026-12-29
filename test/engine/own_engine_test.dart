import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart' hide Evaluation;
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../support/app.dart' show storePreferences;
import '../support/downloads.dart';
import '../support/engine.dart';

const _own = OwnEngine(path: 'D:/engines/some.exe', name: 'Some engine', computer: 'here');

/// Never says anything.
class _SilentEngine extends FakeEngine {
  @override
  void send(String command) => commands.add(command);
}

void main() {
  /// The program that was started last, and all paths that were.
  FakeEngine? program;
  late List<String> started;
  late FakeEngine Function() makeProgram;
  late ProviderContainer container;

  Future<void> open({OwnEngine? own, bool isUnrestricted = true}) async {
    program = null;
    started = [];
    makeProgram = () => FakeEngine(name: 'Some engine 2.0', options: const []);
    storePreferences({if (own != null) PreferenceKey.ownEngine.storageKey: own.write()});
    addTearDown(() => SharedPreferencesAsyncPlatform.instance = null);
    container = ProviderContainer(
      overrides: [
        preferencesProvider.overrideWithValue(await openPreferences()),
        downloadStoreProvider.overrideWithValue(FakeDownloads({Download.stockfish})),
        engineConnectorProvider.overrideWithValue(() async => FakeEngine()),
        engineDeviceProvider.overrideWithValue(
          EngineDevice(name: 'here', processors: 8, isUnrestricted: isUnrestricted),
        ),
        programConnectorProvider.overrideWithValue((path) async {
          started.add(path);
          return program = makeProgram();
        }),
      ],
    );
    addTearDown(container.dispose);
  }

  test('is written, and understood again', () {
    final copy = OwnEngine.read(_own.write());
    expect((copy.path, copy.name, copy.computer), (_own.path, _own.name, _own.computer));
    for (final text in ['', '{}', '[]', '{"path":"D:/some.exe"}']) {
      expect(() => OwnEngine.read(text), throwsFormatException, reason: text);
    }
  });

  group('for the position on the board', () {
    /// The engine that answers, once it has started.
    Future<Engine> engine({bool isChess960 = false}) async {
      container.listen(boardEngineProvider(isChess960), (_, _) {});
      await pumpEventQueue();
      return container.read(boardEngineProvider(isChess960)).requireValue;
    }

    test('it is Stockfish, until the user has chosen another', () async {
      await open();
      expect((await engine()).name, 'Stockfish 19');
      await container.read(ownEngineProvider.notifier).select(_own);
      await pumpEventQueue();
      expect((await engine()).name, 'Some engine 2.0');
      expect(started, [_own.path]);
      // It gets nothing that it does not know.
      expect(program!.commands, ['uci', 'isready']);

      await container.read(ownEngineProvider.notifier).select(null);
      await pumpEventQueue();
      expect((await engine()).name, 'Stockfish 19');
      expect(program!.isClosed, isTrue);
    });

    test('a program is not started on another computer, on a Mac or a phone', () async {
      const elsewhere = OwnEngine(path: 'D:/some.exe', name: 'Some engine', computer: 'there');
      await open(own: elsewhere);
      expect((await engine()).name, 'Stockfish 19');
      await open(own: _own, isUnrestricted: false);
      expect((await engine()).name, 'Stockfish 19');
      expect(started, isEmpty);
    });

    test('Stockfish takes over if the program does not start, and nobody tries again', () async {
      await open(own: _own);
      makeProgram = () => throw const ProcessException('some.exe', []);
      expect((await engine()).name, 'Stockfish 19');
      expect(container.read(engineTroublesProvider), {EngineTrouble.ownEngine});
      expect(container.read(ownEngineInUseProvider), isNull);
      expect(started, hasLength(1));

      // Whatever is chosen next gets its own chance.
      makeProgram = FakeEngine.new;
      await container.read(ownEngineProvider.notifier).select(_own);
      await pumpEventQueue();
      expect(container.read(engineTroublesProvider), isEmpty);
      expect(started, hasLength(2));
    });

    test('one that the user gives up while it starts is no trouble any more', () async {
      await open(own: _own);
      makeProgram = _SilentEngine.new;
      container.listen(boardEngineProvider(false), (_, _) {});
      await pumpEventQueue();
      final silent = program!;
      makeProgram = FakeEngine.new;
      const other = OwnEngine(path: 'D:/other.exe', name: 'Another', computer: 'here');
      await container.read(ownEngineProvider.notifier).select(other);
      await pumpEventQueue();
      silent.die();
      await pumpEventQueue();
      expect(started, [_own.path, other.path]);
      expect(container.read(engineTroublesProvider), isEmpty);
      expect(container.read(ownEngineInUseProvider)!.name, 'Another');
    });

    test('Stockfish plays Chess960 for a program that does not know it', () async {
      await open(own: _own);
      expect((await engine(isChess960: true)).name, 'Stockfish 19');
      expect((await engine()).name, 'Some engine 2.0');
      expect(container.read(engineTroublesProvider), isEmpty);

      await open(own: _own);
      makeProgram = () => FakeEngine(
        name: 'Some engine 2.0',
        options: const ['UCI_Chess960 type check default false'],
      );
      expect((await engine(isChess960: true)).name, 'Some engine 2.0');
    });
  });

  group('is checked before it is used', () {
    ProgramCheck check() => container.read(programCheckProvider);

    Future<void> choose(String path) async {
      container.listen(programCheckProvider, (_, _) {});
      unawaited(container.read(programCheckProvider.notifier).check(path));
      await pumpEventQueue();
    }

    test('and has to say something sensible about a position', () async {
      await open();
      await choose('D:/engines/some.exe');
      expect(check(), (isChecking: true, problem: null));
      expect(program!.position, endsWith('moves e2e4'));
      expect(program!.go, 'go depth 4 movetime 1000');
      program!
        ..report(4, ['cp -20 pv e7e5'])
        ..finish('e7e5');
      await pumpEventQueue();
      expect(check(), (isChecking: false, problem: null));
      expect(program!.isClosed, isTrue);
      final own = container.read(ownEngineProvider)!;
      expect(
        (own.path, own.name, own.computer),
        ('D:/engines/some.exe', 'Some engine 2.0', 'here'),
      );
      expect(container.read(ownEngineInUseProvider), own);
    });

    test('and one that fails leaves everything as it was', () async {
      await open(own: _own);
      Future<void> expectProblem(ProgramProblem problem) async {
        expect(check(), (isChecking: false, problem: problem));
        expect(container.read(ownEngineProvider)!.path, _own.path);
        await pumpEventQueue();
      }

      makeProgram = () => throw const ProcessException('notes.txt', []);
      await choose('D:/notes.txt');
      await expectProblem(ProgramProblem.doesNotStart);

      makeProgram = () => FakeEngine()..die();
      await choose('D:/hello.exe');
      await expectProblem(ProgramProblem.noEngine);

      // It wants to move a piece of the other side.
      makeProgram = FakeEngine.new;
      await choose('D:/nonsense.exe');
      program!
        ..report(4, ['cp -20 pv d2d4'])
        ..finish('d2d4');
      await pumpEventQueue();
      await expectProblem(ProgramProblem.useless);

      await choose('D:/crash.exe');
      program!.die();
      await pumpEventQueue();
      await expectProblem(ProgramProblem.useless);
    });

    test('and nobody has to wait for that', () async {
      await open();
      await choose('D:/engines/slow.exe');
      container.read(programCheckProvider.notifier).cancel();
      await pumpEventQueue();
      expect(check(), (isChecking: false, problem: null));
      expect(program!.isClosed, isTrue);
      expect(container.read(ownEngineProvider), isNull);

      // A second choice takes the place of the first.
      await choose('D:/engines/slow.exe');
      final slow = program!;
      await choose('D:/engines/fast.exe');
      expect(slow.isClosed, isTrue);
      program!
        ..report(4, ['cp -20 pv e7e5'])
        ..finish('e7e5');
      await pumpEventQueue();
      expect(container.read(ownEngineProvider)!.path, 'D:/engines/fast.exe');
    });

    test('and has a name that fits', () async {
      for (final (name, path, shown) in [
        ('  Some \t engine  ', 'D:/some.exe', 'Some engine'),
        (
          'An engine ${'with a long name ' * 5}',
          'D:/long.exe',
          'An engine with a long name with a long…',
        ),
        (null, r'D:\engines\nameless.exe', 'nameless.exe'),
      ]) {
        await open();
        makeProgram = () => FakeEngine(name: name);
        await choose(path);
        program!
          ..report(4, ['cp -20 pv e7e5'])
          ..finish('e7e5');
        await pumpEventQueue();
        expect(container.read(ownEngineProvider)!.name, shown);
      }
    });
  });
}
