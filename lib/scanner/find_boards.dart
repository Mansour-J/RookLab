import 'dart:async';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/scanner/eyes.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';

/// Finds the boards in a picture, in the order in which one reads them: from the top to the bottom, and from left to
/// right. Empty if there are none. It works away from the screen. Tests replace it.
typedef FindBoards = Future<List<FoundBoard>> Function(Picture picture);

/// Goes up by one whenever the eyes have learnt something, so that what older ones saw can be looked at again.
const eyesVersion = 2;

/// The eyes open with the first picture, and then stay open. They look at one picture after the other.
final findBoardsProvider = Provider<FindBoards>((ref) {
  final eyes = _EyesElsewhere();
  ref.onDispose(eyes.close);
  return eyes.look;
});

/// Where to send pictures to, and what completes when nobody is there any more.
typedef _Opened = ({SendPort pictures, Future<Object?> end});

/// Eyes in an isolate, so that the screen does not stop while they look.
class _EyesElsewhere {
  /// Null until there was a picture, and when the eyes could not be opened or have closed. Then the next picture opens
  /// them again.
  Future<_Opened>? _opened;

  Future<List<FoundBoard>> look(Picture picture) async {
    final (:pictures, :end) = await (_opened ?? _open());
    final answer = ReceivePort();
    pictures.send((picture, answer.sendPort));
    return await _receive(answer, end) as List<FoundBoard>;
  }

  /// They still answer for the pictures that they have got.
  void close() => _opened?.then((eyes) => eyes.pictures.send(null)).ignore();

  Future<_Opened> _open() {
    final opened = _opened = _start();
    unawaited(_forgetAfter(opened));
    return opened;
  }

  Future<void> _forgetAfter(Future<_Opened> opened) async {
    try {
      await (await opened).end;
    } on Object {
      // Whoever has sent a picture hears of it.
    }
    if (identical(_opened, opened)) _opened = null;
  }

  static Future<_Opened> _start() async {
    final file = await rootBundle.load('assets/scanner/eyes.bin');
    final ready = ReceivePort(), exit = ReceivePort();
    final end = exit.first;
    await Isolate.spawn(_run, (
      TransferableTypedData.fromList([file]),
      ready.sendPort,
    ), onExit: exit.sendPort);
    return (pictures: await _receive(ready, end) as SendPort, end: end);
  }

  /// The first thing that comes to [port]. Throws if that is an error, or if the isolate has ended before.
  static Future<Object> _receive(ReceivePort port, Future<Object?> end) async {
    final message = await Future.any([port.first, end]);
    port.close();
    return switch (message) {
      null => throw StateError('The eyes have closed'),
      RemoteError() => throw message,
      _ => message,
    };
  }
}

void _run((TransferableTypedData, SendPort) start) {
  final (file, ready) = start;
  final eyes = _outcome(() => Eyes.read(file.materialize().asByteData()));
  if (eyes is! Eyes) return ready.send(eyes);
  final pictures = ReceivePort();
  ready.send(pictures.sendPort);
  pictures.cast<(Picture, SendPort)?>().listen((it) {
    if (it case (final picture, final answer)) {
      answer.send(_outcome(() => eyes.look(picture)));
    } else {
      pictures.close();
    }
  });
}

/// What comes out of [work], or the error with which it ended.
Object _outcome(Object Function() work) {
  try {
    return work();
  } on Object catch (error, stack) {
    return RemoteError('$error', '$stack');
  }
}
