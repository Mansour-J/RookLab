import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderException;
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/statistics/error_report.dart';
import 'package:rooklab/updates/update_installer.dart';
import 'package:sqlite3/sqlite3.dart';

/// The errors of the app. Overridden in `loadApp`.
final errorLogProvider = Provider<ErrorLog>((ref) => ErrorLog());

/// Hears of everything that goes wrong in the app, and passes it on to the statistics without anything of the user.
class ErrorLog {
  /// What has gone wrong before anybody could be told.
  final _early = <ErrorReport>[];
  static const _mostEarly = 10;

  void Function(ErrorReport report)? _tell;

  /// Hears of the errors that nobody has caught, and of those that the app or Flutter has reported. Everything that
  /// happens with them anyway still does.
  void listen() {
    final before = FlutterError.onError;
    FlutterError.onError = (details) {
      before?.call(details);
      addDetails(details);
    };
    final beforeUncaught = PlatformDispatcher.instance.onError;
    PlatformDispatcher.instance.onError = (error, stackTrace) {
      add(error, stackTrace, isHandled: false);
      return beforeUncaught?.call(error, stackTrace) ?? false;
    };
  }

  /// From now on, [tell] hears of every error, and now of those that there were before.
  void tellTo(void Function(ErrorReport report) tell) {
    _tell = tell;
    _early
      ..forEach(tell)
      ..clear();
  }

  /// Nobody is told any more.
  void stopTelling() => _tell = null;

  /// What the app has reported, or Flutter.
  void addDetails(FlutterErrorDetails details) {
    // Such as a picture that is not there without a connection.
    if (details.silent) return;
    final FlutterErrorDetails(:exception, :stack, :library, :context) = details;
    // What Flutter says about the moment can have a text from the screen in it.
    final during = library == ourLibrary ? context?.toDescription() : 'in the $library';
    add(exception, stack, during: during);
  }

  /// How the app calls itself when it reports an error.
  static const ourLibrary = 'RookLab';

  /// The words [during] what it happened have to be from the code. This never fails, because whoever reports an error
  /// has to go on.
  void add(Object error, StackTrace? stackTrace, {String? during, bool isHandled = true}) {
    var (cause, trace) = (error, stackTrace);
    // A provider that needs another one that has failed. The first is what matters.
    while (cause is ProviderException) {
      (cause, trace) = (cause.exception, cause.stackTrace);
    }
    // When several things are done at once, this knows where the first of them has failed.
    if (cause is ParallelWaitError || trace == null && cause is Error) {
      trace = (cause as Error).stackTrace ?? trace;
    }
    final report = ErrorReport(
      // Without the types in it, which can be long.
      type: '${cause.runtimeType}'.split('<').first,
      reason: [?during, ?_reasonFor(cause)].join(': '),
      frames: trace == null ? const [] : Frame.readAll(trace),
      isHandled: isHandled,
    );
    if (_tell case final tell?) {
      try {
        tell(report);
      } on Object {
        // To tell of this one would fail as well.
      }
    } else if (_early.length < _mostEarly) {
      _early.add(report);
    }
  }

  /// Whether [error] is how the app says that something is not there, or not as it should be: no connection, no such
  /// player, a text without a game. It is made for that, so nothing is wrong with the app.
  static bool isExpected(Object error) => switch (error) {
    ProviderException(:final exception) => isExpected(exception),
    MissingDownload() ||
    DownloadException() ||
    OnlineException() ||
    GameTextException() ||
    ImpossiblePosition() => true,
    _ => false,
  };

  /// What can be said about [error] without its text. That could have the name of a file, a player or a game in it.
  static String? _reasonFor(Object error) => switch (error) {
    // These texts are all from our own code.
    EngineException(:final message) => message,
    UpdateException(:final problem) => problem.name,
    DownloadException(:final problem) => problem.name,
    OnlineException(:final problem) => problem.name,
    SqliteException(:final extendedResultCode) => 'SQLite $extendedResultCode',
    FileSystemException(:final osError?) => 'system ${osError.errorCode}',
    SocketException(:final osError?) => 'system ${osError.errorCode}',
    ProcessException(:final errorCode) => 'system $errorCode',
    PlatformException(:final code) when _name.hasMatch(code) => code,
    MissingPluginException() => null,
    // It names only types, such as `type 'Null' is not a subtype of type 'String'`.
    TypeError() => '$error'.split('\n').first,
    RangeError(:final start?, :final end?, :final invalidValue?) =>
      '$invalidValue is not in $start..$end',
    StateError(:final message) when _ofDart.contains(message) => message,
    _ => null,
  };

  /// A name from code, and not a sentence.
  static final _name = RegExp(r'^[A-Za-z][A-Za-z0-9_.-]{0,60}$');

  /// What Dart itself says with a [StateError].
  static const _ofDart = {
    'No element',
    'Too many elements',
    'Too few elements',
    'Future already completed',
    'Stream has already been listened to.',
    'Stream is already closed',
    'Cannot add event after closing',
    'Cannot add new events after calling close',
    'Cannot add event while adding a stream',
  };
}
