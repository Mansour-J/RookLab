import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:rooklab/chessboard/piece_design.dart';

/// Draws a board as books print it, [side] pixels wide. Only works where time is real, as in `runAsync`.
Future<ui.Image> drawPrintedBoard(String fen, {int side = 480, Side bottom = Side.white}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final size = side / 8;
  final board = Setup.parseFen(fen).board;
  for (final square in Square.values) {
    final (column, row) = bottom == Side.white
        ? (square.file, 7 - square.rank)
        : (7 - square.file, square.rank);
    final area = Rect.fromLTWH(column * size, row * size, size, size);
    final isDark = (square.file + square.rank).isEven;
    canvas.drawRect(
      area,
      Paint()..color = isDark ? const Color(0xFFB8B8B8) : const Color(0xFFFFFFFF),
    );
    if (board.pieceAt(square) case final piece?) {
      final asset = PieceDesign.merida.assets[piece.kind]!;
      final key = await asset.obtainKey(ImageConfiguration.empty);
      final bytes = await rootBundle.load(key.name);
      final codec = await ui.instantiateImageCodec(
        bytes.buffer.asUint8List(),
        targetWidth: size.round() * 2,
      );
      final image = (await codec.getNextFrame()).image;
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        area,
        Paint()..filterQuality = FilterQuality.medium,
      );
    }
  }
  canvas.drawRect(
    Rect.fromLTWH(1, 1, side - 2, side - 2),
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3,
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(side, side);
  picture.dispose();
  return image;
}

/// The pixels of an [image] with three bytes each, as PDF has them.
Future<Uint8List> rgbOf(ui.Image image) async {
  final all = (await image.toByteData())!.buffer.asUint8List();
  final pixels = Uint8List(image.width * image.height * 3);
  for (var i = 0; i < image.width * image.height; i++) {
    pixels.setRange(i * 3, i * 3 + 3, all, i * 4);
  }
  return pixels;
}
