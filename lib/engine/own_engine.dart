import 'dart:async';
import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Chess, NormalMove, Square;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/engine/tablebases.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// An engine that the user has added.
final class OwnEngine {
  const OwnEngine({required this.path, required this.name, required this.computer});

  /// Understands what [write] writes. Throws a [FormatException] for anything else.
  factory OwnEngine.read(String text) => switch (jsonDecode(text)) {
    {'path': final String path, 'name': final String name, 'computer': final String computer} =>
      OwnEngine(path: path, name: name, computer: computer),
    _ => throw FormatException('Not an engine', text),
  };

  String write() => jsonEncode({'path': path, 'name': name, 'computer': computer});

  /// Where the program is.
  final String path;

  /// What it calls itself.
  final String name;

  /// The computer on which the user has chosen it. The app starts it on no other, whatever is there under
  /// the same name.
  final String computer;
}

/// The engine that the user has added, if there is one. It is a program on this computer, so it is not in a
/// backup.
final ownEngineProvider = SettingProvider<OwnEngine?>(
  () => Setting.free(
    PreferenceKey.ownEngine,
    read: (text) => text.isEmpty ? null : OwnEngine.read(text),
    write: (engine) => engine?.write() ?? '',
    fallback: null,
  ),
);

/// The same, but only if it can be used here and works.
final ownEngineInUseProvider = Provider<OwnEngine?>((ref) {
  final engine = ref.watch(ownEngineProvider);
  final EngineDevice(:name, :isUnrestricted) = ref.watch(engineDeviceProvider);
  final hasFailed = ref.watch(
    engineTroublesProvider.select((troubles) => troubles.contains(EngineTrouble.ownEngine)),
  );
  return isUnrestricted && engine?.computer == name && !hasFailed ? engine : null;
});

/// How to start a program that is an engine. Tests replace it.
final programConnectorProvider = Provider<Future<EngineConnection> Function(String path)>(
  (ref) => connectToProgram,
);

/// The engine for the position on the board, in a game of Chess960 or in an ordinary one: that of the user
/// if there is one, and Stockfish in its place if it does not work, or does not know the rules.
///
/// Everything else in the app asks Stockfish. What one engine has said about a game cannot be compared with
/// what another says about a move.
final boardEngineProvider = Provider.autoDispose.family<AsyncValue<Engine>, bool>((
  ref,
  isChess960,
) {
  final own = ref.watch(ownEngineInUseProvider);
  if (own == null) return ref.watch(engineProvider);
  final engine = ref.watch(ownEngineStartProvider(own.path));
  final isAble = !isChess960 || (engine.value?.knowsChess960 ?? true);
  return isAble ? engine : ref.watch(engineProvider);
});

/// Another engine, by where it is on this computer.
final ownEngineStartProvider = FutureProvider.autoDispose.family<Engine, String>((ref, path) async {
  final (:threads, :memory, ordinaryMemory: _) = ref.watch(engineSizeProvider);
  final connect = ref.watch(programConnectorProvider);
  final tables = tablebasePathFor(ref);
  final troubles = ref.read(engineTroublesProvider.notifier);
  final starting = () async {
    return Engine.start(
      () => connect(path),
      threads: threads,
      memory: memory,
      tables: tables == null ? null : await tables,
      isTrusted: false,
    );
  }();
  ref.onDispose(() => starting.then((engine) => engine.close()).ignore());
  try {
    return await starting;
  } on Exception {
    // By now the user may have chosen another, which is not to blame.
    if (ref.mounted) troubles.add(EngineTrouble.ownEngine);
    rethrow;
  }
}, retry: (_, _) => null);

/// Why a program cannot be used as an engine.
enum ProgramProblem {
  /// The system does not start it.
  doesNotStart,

  /// It does not talk like an engine, or not within some time.
  noEngine,

  /// It does, but has nothing sensible to say about a position.
  useless,
}

/// What is known about a program that the user has just chosen.
typedef ProgramCheck = ({bool isChecking, ProgramProblem? problem});

/// Finds out whether a program is an engine, before it takes the place of the one that is in use.
final programCheckProvider = NotifierProvider.autoDispose<ProgramChecker, ProgramCheck>(
  ProgramChecker.new,
);

class ProgramChecker extends Notifier<ProgramCheck> {
  static const _nothing = (isChecking: false, problem: null);

  /// Belongs to the latest check. An earlier one no longer matters.
  Object? _token;
  EngineConnection? _connection;

  @override
  ProgramCheck build() {
    ref.onDispose(_stop);
    return _nothing;
  }

  void _stop() {
    _token = null;
    unawaited(_connection?.close());
    _connection = null;
  }

  void cancel() {
    _stop();
    state = _nothing;
  }

  /// Starts the program at [path], and keeps it as the engine of the user if it is one.
  Future<void> check(String path) async {
    _stop();
    final token = _token = Object();
    state = (isChecking: true, problem: null);
    final connect = ref.read(programConnectorProvider);
    ProgramProblem? problem;
    String? name;
    try {
      final engine = await Engine.start(
        () async => _connection = await connect(path),
        threads: 1,
        memory: 16,
        isTrusted: false,
      );
      name = engine.name;
      if (!await _makesSense(engine)) problem = ProgramProblem.useless;
      await engine.close();
    } on EngineException {
      problem = ProgramProblem.noEngine;
    } on Exception {
      problem = ProgramProblem.doesNotStart;
    }
    if (!identical(_token, token)) return;
    _connection = null;
    state = (isChecking: false, problem: problem);
    if (problem != null) return;
    final engine = OwnEngine(
      path: path,
      name: _shortened(name ?? path.split(RegExp(r'[/\\]')).last),
      computer: ref.read(engineDeviceProvider).name,
    );
    await ref.read(ownEngineProvider.notifier).select(engine);
  }

  Future<bool> _makesSense(Engine engine) async {
    const move = NormalMove(from: Square.e2, to: Square.e4);
    try {
      final task = EngineTask(
        start: Chess.initial,
        moves: const [move],
        position: Chess.initial.play(move),
        lines: 1,
        depth: 4,
        time: const Duration(seconds: 1),
      );
      return await engine.evaluate(task) != null;
    } on EngineException {
      return false;
    }
  }

  static const _maxName = 40;

  static String _shortened(String name) {
    final text = name.replaceAll(RegExp(r'[\x00-\x1f\s]+'), ' ').trim();
    return text.length > _maxName ? '${text.substring(0, _maxName - 1).trimRight()}…' : text;
  }
}
