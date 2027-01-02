import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/app/error_log.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/statistics/error_report.dart';
import 'package:rooklab/updates/update_installer.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  late ErrorLog log;
  late List<ErrorReport> told;

  setUp(() {
    told = [];
    log = ErrorLog()..tellTo(told.add);
  });

  /// What is said about [error].
  String describe(Object error) {
    log.add(error, StackTrace.current);
    final ErrorReport(:type, :reason) = told.removeLast();
    return reason.isEmpty ? type : '$type: $reason';
  }

  test('says what is known about an error, but never what it says itself', () {
    const secret = r'C:\Users\Ada Lovelace\Immortal game.pgn';
    Object typeError() {
      try {
        return (jsonDecode('{"a": "$secret"}'.replaceAll(r'\', '/')) as Map)['a'] as int;
      } on TypeError catch (error) {
        return error;
      }
    }

    final errors = <Object, String>{
      StateError(secret): 'StateError',
      StateError('No element'): 'StateError: No element',
      ArgumentError.value(secret, 'name', secret): 'ArgumentError',
      const FormatException(secret, secret, 3): 'FormatException',
      Exception(secret): '_Exception',
      secret: 'String',
      AssertionError(secret): 'AssertionError',
      FlutterError(secret): 'FlutterError',
      RangeError.index(5, [1, 2, 3], secret, secret): 'IndexError: 5 is not in 0..2',
      RangeError.range(5, 0, 3, secret, secret): 'RangeError: 5 is not in 0..3',
      RangeError.value(5, secret, secret): 'RangeError',
      const FileSystemException(secret, secret, OSError(secret, 32)):
          'FileSystemException: system 32',
      const FileSystemException(secret, secret): 'FileSystemException',
      const SocketException(secret, osError: OSError(secret, 7)): 'SocketException: system 7',
      const ProcessException(secret, [secret], secret, 193): 'ProcessException: system 193',
      SqliteException(extendedResultCode: 11, message: secret): 'SqliteException: SQLite 11',
      PlatformException(code: 'refused', message: secret, details: secret):
          'PlatformException: refused',
      PlatformException(code: secret): 'PlatformException',
      MissingPluginException(secret): 'MissingPluginException',
      const EngineException('It ended'): 'EngineException: It ended',
      const UpdateException(UpdateProblem.conflict): 'UpdateException: conflict',
      const DownloadException(DownloadProblem.noRoom): 'DownloadException: noRoom',
      const OnlineException(OnlineProblem.siteFailed): 'OnlineException: siteFailed',
      const UnknownNotation(secret): 'UnknownNotation',
    };
    errors.forEach((error, words) => expect(describe(error), words));
    expect(describe(typeError()), contains("type 'String' is not a subtype of type 'int'"));
  });

  test('says when it happened in our own words, and not in those of Flutter', () {
    FlutterErrorDetails details(String library, {bool silent = false}) => FlutterErrorDetails(
      exception: StateError('No element'),
      stack: StackTrace.current,
      library: library,
      context: ErrorDescription('building Text("Ada")'),
      silent: silent,
    );
    log
      ..addDetails(details('widgets library'))
      ..addDetails(details('image resource service', silent: true))
      ..addDetails(
        FlutterErrorDetails(
          exception: const FileSystemException('', 'x', OSError('', 5)),
          library: ErrorLog.ourLibrary,
          context: ErrorDescription('while reading the settings'),
        ),
      );
    expect(told.map((report) => report.reason), [
      'in the widgets library: No element',
      'while reading the settings: system 5',
    ]);
  });

  test('looks for the first cause', () async {
    final broken = Provider<int>((ref) => throw UnsupportedError('no'));
    final next = Provider<int>((ref) => ref.watch(broken));
    final container = ProviderContainer(retry: (_, _) => null);
    addTearDown(container.dispose);
    try {
      container.read(next);
    } on Object catch (error, stackTrace) {
      log.add(error, stackTrace);
    }
    expect(told.single.type, 'UnsupportedError');
    expect(told.single.frames.first.file, 'error_log_test.dart');

    Future<int> breakDown() async => throw StateError('No element');
    try {
      await (Future.value(1), breakDown()).wait;
    } on Object catch (error, stackTrace) {
      log.add(error, stackTrace);
    }
    expect(told.last.type, 'ParallelWaitError');
    expect(told.last.frames.first.function, contains('breakDown'));
  });

  test('takes the place from the error if nobody else knows it', () {
    Object error() {
      try {
        return <int>[].first;
      } on StateError catch (error) {
        return error;
      }
    }

    log.add(error(), null);
    expect(told.single.frames, isNotEmpty);
    log.add('nothing', null);
    expect(told.last.frames, isEmpty);
  });

  test('keeps what happens before somebody is there to be told', () {
    final early = ErrorLog();
    for (var i = 0; i < 30; i++) {
      early.add(StateError('No element'), null, during: 'number $i');
    }
    early.tellTo(told.add);
    expect(told, hasLength(10));
    expect(told.first.reason, startsWith('number 0'));
    early.add(StateError('No element'), null);
    expect(told, hasLength(11));
    early.stopTelling();
    early.add(StateError('No element'), null);
    expect(told, hasLength(11));
  });

  test('does no harm if nobody can be told', () {
    log
      ..tellTo((_) => throw StateError('closed'))
      ..add(StateError('No element'), StackTrace.current);
    expect(told, isEmpty);
  });

  test('knows what is not the fault of the app', () {
    for (final error in [
      const MissingDownload(Download.maia),
      const OnlineException(OnlineProblem.notConnected),
      const DownloadException(DownloadProblem.noRoom),
      const ImpossiblePosition(),
      const UnknownNotation('e9'),
    ]) {
      expect(ErrorLog.isExpected(error), isTrue, reason: '$error');
    }
    for (final error in [StateError(''), const EngineException(''), TimeoutException('')]) {
      expect(ErrorLog.isExpected(error), isFalse, reason: '$error');
    }
  });

  test('hears of everything, and everybody else still does too', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final reported = <Object>[];
    final (onError, onUncaught) = (FlutterError.onError, PlatformDispatcher.instance.onError);
    addTearDown(() {
      FlutterError.onError = onError;
      PlatformDispatcher.instance.onError = onUncaught;
    });
    FlutterError.onError = (details) => reported.add(details.exception);
    PlatformDispatcher.instance.onError = null;
    log.listen();
    FlutterError.reportError(FlutterErrorDetails(exception: StateError('No element')));
    expect(reported, hasLength(1));
    // Dart writes it into the log of the system if nobody has taken care of it.
    expect(PlatformDispatcher.instance.onError!('text', StackTrace.current), isFalse);
    expect(told.map((report) => (report.type, report.isHandled)), [
      ('StateError', true),
      ('String', false),
    ]);
    PlatformDispatcher.instance.onError = (_, _) => true;
    log.listen();
    expect(PlatformDispatcher.instance.onError!('text', StackTrace.current), isTrue);
  });

  test('gets no words from a user when the app reports an error', () {
    final reports = [
      for (final file in Directory('lib').listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          for (final match in RegExp(
            r'(?:reportStorageError\(|ErrorDescription\(|during: )([^;]*?)\)?[;,]\n',
          ).allMatches(file.readAsStringSync()))
            if (match[1]!.contains(r'$')) match[1]!,
    ];
    // The name of one of our own files.
    expect(reports, ["error, stackTrace, 'while reading \$name'"]);
  });
}
