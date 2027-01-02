import 'dart:async';
import 'dart:isolate';

import 'package:rooklab/documents/document.dart';

/// Runs [job] in an isolate of its own, and stops it after [limit]. Some files are made to keep a reader busy for ever.
/// Whatever goes wrong then is a [DocumentException], because nothing but the file can be the reason.
Future<T> runWithin<T>(Duration limit, T Function() job) async {
  final answers = ReceivePort();
  final isolate = await Isolate.spawn(
    _run<T>,
    (job, answers.sendPort),
    onError: answers.sendPort,
    onExit: answers.sendPort,
    debugName: 'A book',
  );
  final Object? answer = await answers.first.timeout(limit, onTimeout: () => null);
  answers.close();
  isolate.kill(priority: Isolate.immediate);
  return switch (answer) {
    (final T result,) => result,
    final DocumentProblem problem => throw DocumentException(problem),
    _ => throw DocumentException(DocumentProblem.damaged, answer ?? 'It took too long'),
  };
}

void _run<T>((T Function(), SendPort) message) {
  final (job, answer) = message;
  Object? result;
  try {
    result = (job(),);
  } on DocumentException catch (error) {
    result = error.problem;
  }
  Isolate.exit(answer, result);
}
