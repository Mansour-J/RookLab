import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';

Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..drawColor(const ui.Color(0xFF0000FF), ui.BlendMode.src)
    ..drawRect(const ui.Rect.fromLTWH(0, 0, 1, 1), ui.Paint()..color = const ui.Color(0xFFFF0000));
  final image = await recorder.endRecording().toImage(width, height);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('reads a picture as pixels, row by row', () async {
    final picture = (await Picture.read(await _png(3, 2)))!;
    expect((picture.width, picture.height), (3, 2));
    expect(picture.pixels.sublist(0, 8), [255, 0, 0, 255, 0, 0, 255, 255]);
    expect(picture.pixels, hasLength(24));
  });

  test('makes a large picture smaller, and keeps its shape', () async {
    final picture = (await Picture.read(await _png(400, 100), longest: 200))!;
    expect((picture.width, picture.height), (200, 50));
  });

  test('says when something is not a picture', () async {
    expect(await Picture.read(Uint8List.fromList([1, 2, 3])), isNull);
    expect(await Picture.read(Uint8List(0)), isNull);
  });

  test('a found board knows its pieces, and can be turned', () {
    final found = FoundBoard(
      corners: const [ui.Offset.zero, ui.Offset(8, 0), ui.Offset(8, 8), ui.Offset(0, 8)],
      squares: [
        for (final square in Square.values)
          (
            piece: square == Square.a1 ? Piece.whiteKing : null,
            certainty: square == Square.h8 ? 0.5 : 1,
            isMarked: square == Square.b1,
          ),
      ],
      turn: Side.black,
    );
    expect(found.board.pieceAt(Square.a1), Piece.whiteKing);
    expect(found.board.occupied.size, 1);
    expect(found.certainty, 0.5);

    final turned = found.turned();
    expect(turned.board.pieceAt(Square.h8), Piece.whiteKing);
    expect(turned.squares[Square.g8].isMarked, isTrue);
    expect((turned.bottom, turned.turn), (Side.black, Side.black));
  });
}
