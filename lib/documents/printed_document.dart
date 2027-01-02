import 'dart:async';
import 'dart:collection';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Size;

import 'package:rooklab/documents/djvu/djvu_pages.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/pdf_pages.dart';
import 'package:rooklab/scanner/picture.dart';

/// More pixels than any screen has. A page is drawn in parts when it gets larger than this.
const maxPixels = 24 * 1000 * 1000;

/// Opens a file with pages that look as they were printed. Throws a [DocumentException] if that does not work.
Future<PrintedDocument> openPrinted(String path, DocumentFormat format) async {
  final facts = await _worker.run(_opening(path, format));
  if (facts == null) throw const DocumentException(DocumentProblem.damaged);
  final document = _PrintedDocument(facts);
  if (facts.sizes.isEmpty) {
    await document.close();
    throw const DocumentException(DocumentProblem.damaged);
  }
  return document;
}

typedef _Facts = ({int id, String? title, List<Size> sizes, List<Chapter> chapters});

final class _PrintedDocument implements PrintedDocument {
  _PrintedDocument(this._facts);

  final _Facts _facts;
  bool _isClosed = false;

  @override
  String? get title => _facts.title;

  @override
  int get length => _facts.sizes.length;

  @override
  List<Chapter> get chapters => _facts.chapters;

  @override
  Size sizeOf(int page) => _facts.sizes[page - 1];

  @override
  Future<Uint8List?> draw(
    int page, {
    required int width,
    required int height,
    PagePart? part,
    bool isInBackground = false,
    bool Function()? isWanted,
  }) async {
    final whole = (left: 0, top: 0, width: width, height: height);
    final wanted = part ?? whole;
    assert(wanted.width * wanted.height <= maxPixels, 'Draw it in parts');
    final pixels = await _try(
      _drawing(_facts.id, page, width, height, wanted),
      isInBackground: isInBackground,
      isWanted: isWanted,
    );
    return pixels?.materialize().asUint8List();
  }

  @override
  Stream<Picture?> picturesOf(int page) async* {
    final (:width, :height) = pixelsFor(sizeOf(page), longest: Picture.longestSide.toDouble());
    final pixels = await draw(page, width: width, height: height, isInBackground: true);
    yield pixels == null ? null : Picture(width: width, height: height, pixels: pixels);
  }

  @override
  Future<String> textOf(int page) async =>
      await _try(_reading(_facts.id, page), isInBackground: true) ?? '';

  /// A page that cannot be read is no reason not to show the others.
  Future<T?> _try<T>(
    T Function() job, {
    required bool isInBackground,
    bool Function()? isWanted,
  }) async {
    try {
      return await _worker.run(
        job,
        isInBackground: isInBackground,
        isWanted: () => !_isClosed && (isWanted?.call() ?? true),
      );
    } on DocumentException {
      return null;
    }
  }

  @override
  Future<void> close() async {
    if (_isClosed) return;
    _isClosed = true;
    await _worker.run(_closing(_facts.id));
  }
}

// What follows runs in the isolate. These are functions of their own, so that they take along only what they need.

final _open = <int, PageSource>{};
int _lastId = 0;

_Facts Function() _opening(String path, DocumentFormat format) => () {
  final source = switch (format) {
    DocumentFormat.pdf => PdfPages.open(path),
    DocumentFormat.djvu => DjvuPages.open(path),
    DocumentFormat.epub => throw ArgumentError.value(format, 'format', 'Has no printed pages'),
  };
  final id = ++_lastId;
  _open[id] = source;
  return (id: id, title: source.title, sizes: source.sizes, chapters: source.chapters);
};

TransferableTypedData Function() _drawing(int id, int page, int width, int height, PagePart part) =>
    () => TransferableTypedData.fromList([
      _open[id]!.draw(page, width: width, height: height, part: part),
    ]);

String Function() _reading(int id, int page) =>
    () => _open[id]!.textOf(page);

void Function() _closing(int id) =>
    () => _open.remove(id)?.close();

/// There is only one, because PDFium must not be used by two at the same time.
final _worker = _Worker();

typedef _Job = ({Future<void> Function() run, bool isInBackground});

/// An isolate that does one job after the other. It stays when it has nothing to do, because it costs next to nothing.
final class _Worker {
  Future<SendPort>? _isolate;

  final _waiting = Queue<_Job>();
  bool _isBusy = false;

  /// Runs [job] when everything that is more urgent is done. Returns null if it [isWanted] no longer by then.
  Future<T?> run<T>(T Function() job, {bool isInBackground = false, bool Function()? isWanted}) {
    final answer = Completer<T?>();
    Future<void> go() async {
      try {
        answer.complete((isWanted?.call() ?? true) ? await _send(job) : null);
      } on Object catch (error, stackTrace) {
        answer.completeError(error, stackTrace);
      }
    }

    _waiting.add((run: go, isInBackground: isInBackground));
    unawaited(_goOn());
    return answer.future;
  }

  Future<void> _goOn() async {
    if (_isBusy) return;
    _isBusy = true;
    while (_waiting.isNotEmpty) {
      final next = _waiting.firstWhere((it) => !it.isInBackground, orElse: () => _waiting.first);
      _waiting.remove(next);
      await next.run();
    }
    _isBusy = false;
  }

  Future<T> _send<T>(T Function() job) async {
    final isolate = await (_isolate ??= _start());
    final answer = ReceivePort();
    isolate.send((job, answer.sendPort));
    final reply = await answer.first;
    return switch (reply) {
      (final DocumentProblem problem,) => throw DocumentException(problem),
      // The error itself may be something that cannot be sent.
      (final String error, final String stackTrace) => Error.throwWithStackTrace(
        StateError(error),
        StackTrace.fromString(stackTrace),
      ),
      [final T result] => result,
      _ => throw StateError('An answer that nobody knows'),
    };
  }

  static Future<SendPort> _start() async {
    final started = ReceivePort();
    await Isolate.spawn(_work, started.sendPort, debugName: 'Documents');
    return await started.first as SendPort;
  }

  static void _work(SendPort started) {
    final jobs = ReceivePort();
    started.send(jobs.sendPort);
    jobs.listen((message) {
      final (Object? Function() job, SendPort answer) = message as (Object? Function(), SendPort);
      try {
        answer.send([job()]);
      } on Object catch (error, stackTrace) {
        answer.send(switch (error) {
          DocumentException(:final problem) => (problem,),
          // A page that is too large for this device is like one that cannot be read.
          OutOfMemoryError() => (DocumentProblem.damaged,),
          _ => ('$error', '$stackTrace'),
        });
      }
    });
  }
}

/// How many pixels a page should have to be [longest] pixels long. Never more than [maxPixels].
({int width, int height}) pixelsFor(Size size, {required double longest}) {
  final scale = longest / math.max(size.width, size.height);
  return (
    width: math.max(1, (size.width * scale).round()),
    height: math.max(1, (size.height * scale).round()),
  );
}
