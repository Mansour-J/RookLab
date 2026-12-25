import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// A text that is still there the next time the app is started.
class SavedText {
  SavedText({this.initial, required this._write});

  /// Opens the file [name] in the folder for the app's own data. It need not exist yet.
  static Future<SavedText> open(String name) async {
    final directory = await getApplicationSupportDirectory();
    final path = '${directory.path}${Platform.pathSeparator}$name';
    String? initial;
    try {
      final file = File(path);
      if (file.existsSync()) initial = await file.readAsString();
    } on FileSystemException catch (error, stackTrace) {
      _report(error, stackTrace, 'while reading $name');
    }
    return SavedText(
      initial: initial,
      write: (text) async {
        // The file is replaced as a whole, so that it is never half written, not even after a crash or a
        // power cut.
        final draft = File('$path.new');
        await draft.writeAsString(text, flush: true);
        await draft.rename(path);
      },
    );
  }

  /// What was saved when the app was started, or null if there was nothing.
  final String? initial;

  final Future<void> Function(String text) _write;

  /// Returns the text that is still to be written.
  String Function()? _next;

  Timer? _timer;
  Future<void>? _writing;

  /// Saves what [text] returns in the place of what was saved before.
  ///
  /// This happens a moment later, and [text] is not called before that: often more changes follow at
  /// once, and putting a long text together takes time too.
  void save(String Function() text) {
    _next = text;
    _timer ??= Timer(const Duration(seconds: 1), flush);
  }

  /// Writes what is still to be written now. Completes when that is done.
  Future<void> flush() {
    _timer?.cancel();
    _timer = null;
    // Never two at a time. What is saved during a write is written after it.
    return _writing ??= _writeAll().whenComplete(() => _writing = null);
  }

  Future<void> _writeAll() async {
    while (_next != null) {
      final text = _next!;
      _next = null;
      try {
        await _write(text());
      } on Object catch (error, stackTrace) {
        // The app can go on without. The next change is a new attempt.
        _report(error, stackTrace, 'while saving a text');
      }
    }
  }

  static void _report(Object error, StackTrace stackTrace, String context) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'RookLab',
          context: ErrorDescription(context),
        ),
      );
}
