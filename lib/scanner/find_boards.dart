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
const eyesVersion = 1;

/// The eyes open with the first picture, and then stay open. They look at one picture after the other.
final findBoardsProvider = Provider<FindBoards>((ref) {
  final eyes = _EyesElsewhere();
  ref.onDispose(eyes.close);
  return eyes.look;
});

/// Eyes in an isolate, so that the screen does not stop while they look.
class _EyesElsewhere {
  /// Where to send pictures to. Null until there was one.
  Future<SendPort>? _opened;

  Future<List<FoundBoard>> look(Picture picture) async {
    final eyes = await (_opened ??= _open());
    final answer = ReceivePort();
    eyes.send((picture, answer.sendPort));
    return await answer.first as List<FoundBoard>;
  }

  /// They still answer for the pictures that they have got.
  void close() => unawaited(_opened?.then((eyes) => eyes.send(null)));

  static Future<SendPort> _open() async {
    final file = await rootBundle.load('assets/scanner/eyes.bin');
    final ready = ReceivePort();
    await Isolate.spawn(_run, (TransferableTypedData.fromList([file]), ready.sendPort));
    return await ready.first as SendPort;
  }
}

void _run((TransferableTypedData, SendPort) start) {
  final (file, ready) = start;
  final eyes = Eyes.read(file.materialize().asByteData());
  final pictures = ReceivePort();
  ready.send(pictures.sendPort);
  pictures.cast<(Picture, SendPort)?>().listen((it) {
    if (it case (final picture, final answer)) {
      answer.send(eyes.look(picture));
    } else {
      pictures.close();
    }
  });
}
