import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:multistockfish/multistockfish.dart';

/// A program that was an engine has ended by itself, and has said with this [code] that something was wrong. On
/// Windows that is for example -1073741795 if the processor does not know one of its instructions.
class EngineCrash implements Exception {
  const EngineCrash(this.code);

  final int code;

  @override
  String toString() => 'EngineCrash: $code';
}

/// A running engine that can be sent lines of text and answers with lines of text.
abstract interface class EngineConnection {
  /// What the engine says. Ends when the engine is gone, with an [EngineCrash] if it says why. Can be listened to
  /// once.
  Stream<String> get lines;

  void send(String command);

  /// Ends the engine, and waits until it is gone.
  Future<void> close();
}

/// Starts Stockfish: on a phone as a part of the app, and on a desktop as a [program], because the library
/// for phones does not run there. Without a [program] it is the one next to the app.
Future<EngineConnection> connectToStockfish([File? program]) =>
    _isPhone ? _LibraryConnection.open() : ProcessConnection.open(program ?? _programInApp);

/// Starts another engine, in the folder where it is, because some look there for files of their own.
Future<EngineConnection> connectToProgram(String path) async {
  final program = File(path);
  final connection = await ProcessConnection.open(program, folder: program.parent);
  _programs.add(connection._process);
  unawaited(connection._process.exitCode.whenComplete(() => _programs.remove(connection._process)));
  return connection;
}

final _programs = <Process>{};

/// Ends the engines that [connectToProgram] has started, for when the app is closed. Not every engine
/// notices by itself that nobody talks to it any more, and it could think for ever.
void endPrograms() {
  for (final program in _programs) {
    program.kill(ProcessSignal.sigkill);
  }
}

final _isPhone = Platform.isAndroid || Platform.isIOS;

/// Whether this app has Stockfish in it. On a Mac the build puts it there.
bool get hasStockfish => _isPhone || _programInApp.existsSync();

File get _programInApp {
  final app = File(Platform.resolvedExecutable).parent.path;
  return File('$app/stockfish${Platform.isWindows ? '.exe' : ''}');
}

/// An engine that runs as a program of its own. It ends by itself if the app does, because its input
/// ends then.
class ProcessConnection implements EngineConnection {
  ProcessConnection._(this._process) {
    // A program that has gone cannot be written to. That it has is noticed by the end of its output.
    _process.stdin.done.ignore();
    _process.stderr.drain<void>().ignore();
  }

  static Future<ProcessConnection> open(File program, {Directory? folder}) async =>
      ProcessConnection._(
        await Process.start(program.path, const [], workingDirectory: folder?.path),
      );

  final Process _process;

  @override
  late final lines = _readLines();

  Stream<String> _readLines() async* {
    yield* _process.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter());
    // It may have stopped talking without having ended.
    final code = await _process.exitCode.timeout(const Duration(seconds: 1), onTimeout: () => 0);
    if (code != 0) throw EngineCrash(code);
  }

  @override
  void send(String command) => _process.stdin.write('$command\n');

  @override
  Future<void> close() async {
    send('quit');
    await _process.exitCode.timeout(
      const Duration(seconds: 2),
      onTimeout: () {
        _process.kill(ProcessSignal.sigkill);
        return _process.exitCode;
      },
    );
  }
}

/// An engine that runs on threads of the app. There can be only one.
class _LibraryConnection implements EngineConnection {
  _LibraryConnection._(this._stockfish);

  /// Completes when the previous engine is gone, which has to happen before the next can start.
  static Future<void> _previous = Future.value();

  static Future<_LibraryConnection> open() async {
    // Someone else may start waiting while this does.
    for (Future<void>? last; last != _previous;) {
      last = _previous;
      await last;
    }
    return _LibraryConnection._(await Stockfish.create());
  }

  final Stockfish _stockfish;

  @override
  Stream<String> get lines => _stockfish.stdout;

  @override
  void send(String command) {
    // Otherwise it is gone, which the end of its output tells.
    if (_stockfish.state.value == StockfishState.ready) _stockfish.stdin = command;
  }

  @override
  Future<void> close() => _previous = _stockfish.dispose();
}
