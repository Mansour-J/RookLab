import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show Element;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/pictures/picture_channel.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/sheets/sheet_painter.dart';

/// What the system does with pictures, without a system.
class FakePictures implements PictureChannel {
  /// The picture on the clipboard.
  Uint8List? clipboard;

  List<Picture> screens = const [];

  /// What was taken while the app was closed.
  Uint8List? lostPhoto;

  /// What the user has given to other apps, by the name of the file.
  final shared = <String, Uint8List>{};

  /// Whether what is copied or shared cannot be read, and the screens neither.
  bool isBroken = false;

  Uint8List? _waiting;
  void Function()? _onArrival;

  /// Another app shares a picture with this one. If the app is closed, this opens it.
  void arrive(Uint8List file) {
    _waiting = file;
    _onArrival?.call();
  }

  void _check() {
    if (isBroken) throw PlatformException(code: 'failed');
  }

  @override
  Future<Uint8List?> paste() async {
    _check();
    return clipboard;
  }

  @override
  Future<bool> copy(Uint8List png) async {
    _check();
    clipboard = png;
    return true;
  }

  @override
  Future<void> share(Uint8List png, {required String name}) async => shared[name] = png;

  @override
  Future<List<Picture>> captureScreens() async {
    _check();
    return screens;
  }

  @override
  Future<Uint8List?> take() async {
    _check();
    final file = _waiting;
    _waiting = null;
    return file;
  }

  @override
  void listen(void Function()? onArrival) => _onArrival = onArrival;
}

/// The side of a board in [pictureOf], and how far it is from the edge and from the next one.
const boardSide = 320.0;
const boardGap = 40.0;

/// Where the boards of [pictureOf] are.
List<Offset> cornersOfBoard(int index) {
  final left = boardGap + index % 2 * (boardSide + boardGap);
  final top = boardGap + index ~/ 2 * (boardSide + boardGap);
  return [
    Offset(left, top),
    Offset(left + boardSide, top),
    Offset(left + boardSide, top + boardSide),
    Offset(left, top + boardSide),
  ];
}

/// A page with the [boards], two in a row, as a PNG file.
Future<Uint8List> pictureOf(WidgetTester tester, List<Board> boards) async {
  final columns = boards.length > 1 ? 2 : 1;
  final rows = (boards.length / 2).ceil().clamp(1, 9);
  final size = Size(
    boardGap + columns * (boardSide + boardGap),
    boardGap + rows * (boardSide + boardGap),
  );
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder)..drawColor(const ui.Color(0xFFFFFFFF), ui.BlendMode.src);
  const side = boardSide / 8;
  for (final (index, board) in boards.indexed) {
    canvas
      ..save()
      ..translate(cornersOfBoard(index).first.dx, cornersOfBoard(index).first.dy);
    for (final square in Square.values) {
      final place = Offset(square.file * side, (7 - square.rank) * side);
      canvas.drawRect(
        place & const Size.square(side),
        ui.Paint()..color = ui.Color((square.file + square.rank).isOdd ? 0xFFF0D9B5 : 0xFFB58863),
      );
      if (board.pieceAt(square) case final piece?) {
        canvas
          ..save()
          ..translate(place.dx, place.dy)
          ..scale(side / 45);
        paintPiece(canvas, piece);
        canvas.restore();
      }
    }
    canvas.restore();
  }
  final recording = recorder.endRecording();
  return (await tester.runAsync(() async {
    final image = await recording.toImage(size.width.round(), size.height.round());
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return png!.buffer.asUint8List();
  }))!;
}

/// What the eyes say about a [board] where [pictureOf] has it. They are not certain of the [unsure] squares.
FoundBoard foundBoard(
  Board board, {
  int at = 0,
  Set<Square> unsure = const {},
  Side bottom = Side.white,
  Side? turn,
}) => FoundBoard(
  corners: cornersOfBoard(at),
  squares: [
    for (final square in Square.values)
      (
        piece: board.pieceAt(square),
        certainty: unsure.contains(square) ? 0.5 : 0.99,
        isMarked: false,
      ),
  ],
  bottom: bottom,
  turn: turn,
);

/// Eyes that see what a test says: these [boards] in every picture.
Override eyesThatSee(
  List<Board> boards, {
  Set<Square> unsure = const {},
  Side bottom = Side.white,
  Side? turn,
}) => findBoardsProvider.overrideWithValue(
  (_) async => [
    for (final (index, board) in boards.indexed)
      foundBoard(board, at: index, unsure: unsure, bottom: bottom, turn: turn),
  ],
);

extension PictureTester on WidgetTester {
  /// Taps something that leads to a picture.
  Future<void> tapAndWait(FinderBase<Element> finder) async {
    await ensureVisible(finder);
    await pumpAndSettle();
    await tap(finder);
    await waitForPictures();
  }

  /// Pictures are decoded in real time, which stands still in a test otherwise. Waits longer as long as something
  /// [isMissing], or the page still looks for boards.
  Future<void> waitForPictures({bool Function()? isMissing}) async {
    bool isBusy() =>
        find.text('Looking for boards').evaluate().isNotEmpty || (isMissing?.call() ?? false);
    for (var i = 0; i < 12 || i < 400 && isBusy(); i++) {
      await runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await pump(const Duration(milliseconds: 50));
    }
    await pumpAndSettle();
  }
}
