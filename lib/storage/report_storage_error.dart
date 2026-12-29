import 'package:flutter/foundation.dart';

/// How often stored data could not be read or written since the app was started.
final storageErrors = ValueNotifier(0);

/// Reports that stored data could not be read or written. The app goes on without it.
///
/// The [context] says when it happened, such as "while reading the settings".
void reportStorageError(Object error, StackTrace stackTrace, String context) {
  storageErrors.value++;
  FlutterError.reportError(
    FlutterErrorDetails(
      exception: error,
      stack: stackTrace,
      library: 'RookLab',
      context: ErrorDescription(context),
    ),
  );
}
