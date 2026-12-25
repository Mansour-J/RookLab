import 'package:flutter/foundation.dart';

/// Reports that stored data could not be read or written. The app goes on without it.
///
/// The [context] says when it happened, such as "while reading the settings".
void reportStorageError(Object error, StackTrace stackTrace, String context) =>
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: 'RookLab',
        context: ErrorDescription(context),
      ),
    );
