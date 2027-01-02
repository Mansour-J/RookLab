import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:chessground/chessground.dart' show PieceAssets;
import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:rooklab/design/theme.dart';

/// A picture of a position, to give to others: always on white, and with letters that one can read on a phone.
class PositionPicture extends CustomPainter {
  const PositionPicture({
    required this.board,
    required this.orientation,
    required this.light,
    required this.dark,
    required this.pieces,
    this.turn,
    this.fen,
  });

  final Board board;
  final Side orientation;

  /// The colours of the squares.
  final Color light;
  final Color dark;

  final Map<PieceKind, ui.Image> pieces;

  /// Whose turn it is, in words. Null if the picture does not say it.
  final ({Side side, String text})? turn;

  /// Written below the board. Null if it is not.
  final String? fen;

  static const _square = 135.0;
  static const _margin = 30.0;
  static const _boardSide = _square * 8;
  static const double _turnHeight = 62;
  static const double _fenHeight = 48;

  /// In pixels. It can be painted in any size.
  Size get size => Size(
    _boardSide + 2 * _margin,
    _boardSide + 2 * _margin + (turn == null ? 0 : _turnHeight) + (fen == null ? 0 : _fenHeight),
  );

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / this.size.width)
      ..drawRect(Offset.zero & this.size, Paint()..color = const Color(0xFFFFFFFF))
      ..translate(_margin, _margin);
    for (final square in Square.values) {
      _paintSquare(canvas, square);
    }
    var top = _boardSide;
    if (turn case (:final side, :final text)) {
      final centre = Offset(18, top + _turnHeight / 2 + 8);
      canvas
        ..drawCircle(centre, 15, Paint()..color = const Color(0xFF1B1B1B))
        ..drawCircle(
          centre,
          12,
          Paint()..color = Color(side == Side.white ? 0xFFFFFFFF : 0xFF1B1B1B),
        );
      _write(canvas, text, Offset(46, centre.dy), size: 34, width: _boardSide - 46);
      top += _turnHeight;
    }
    if (fen case final fen?) {
      _write(canvas, fen, Offset(0, top + _fenHeight / 2 + 8), size: 26, width: _boardSide);
    }
    canvas.restore();
  }

  void _paintSquare(Canvas canvas, Square square) {
    final (column, row) = orientation == Side.white
        ? (square.file, 7 - square.rank)
        : (7 - square.file, square.rank);
    final place = Rect.fromLTWH(column * _square, row * _square, _square, _square);
    final isLight = (square.file + square.rank).isOdd;
    canvas.drawRect(place, Paint()..color = isLight ? light : dark);
    final letters = isLight ? dark : light;
    if (column == 7) {
      _write(
        canvas,
        square.rank.name,
        place.topRight + const Offset(-20, 18),
        size: 24,
        width: 20,
        color: letters,
      );
    }
    if (row == 7) {
      _write(
        canvas,
        square.file.name,
        place.bottomLeft + const Offset(6, -18),
        size: 24,
        width: 20,
        color: letters,
      );
    }
    if (board.pieceAt(square) case final piece?) {
      if (pieces[piece.kind] case final image?) {
        paintImage(canvas: canvas, rect: place, image: image, filterQuality: FilterQuality.medium);
      }
    }
  }

  /// Writes a line whose middle is at the height of [start]. It gets smaller if it does not fit into the [width].
  static void _write(
    Canvas canvas,
    String text,
    Offset start, {
    required double size,
    required double width,
    Color color = const Color(0xFF1B1B1B),
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontFamily: AppTheme.fontFamily,
          fontSize: size,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas
      ..save()
      ..translate(start.dx, start.dy)
      ..scale(math.min(1, width / painter.width));
    painter
      ..paint(canvas, Offset(0, -painter.height / 2))
      ..dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(PositionPicture oldDelegate) =>
      oldDelegate.board != board ||
      oldDelegate.orientation != orientation ||
      oldDelegate.light != light ||
      oldDelegate.dark != dark ||
      oldDelegate.pieces != pieces ||
      oldDelegate.turn != turn ||
      oldDelegate.fen != fen;

  /// The picture as a PNG file.
  Future<Uint8List> toPng() async {
    final recorder = ui.PictureRecorder();
    paint(Canvas(recorder), size);
    final recording = recorder.endRecording();
    final image = await recording.toImage(size.width.round(), size.height.round());
    final png = (await image.toByteData(format: ui.ImageByteFormat.png))!;
    image.dispose();
    recording.dispose();
    return png.buffer.asUint8List();
  }
}

/// The pieces in the largest size that there is. Those on the screen are smaller on most computers.
Future<Map<PieceKind, ui.Image>> loadLargePieces(PieceAssets assets) async => {
  for (final MapEntry(key: kind, value: asset) in assets.entries) kind: await _load(asset),
};

Future<ui.Image> _load(AssetImage asset) async {
  final key = await asset.obtainKey(const ImageConfiguration(devicePixelRatio: 4));
  final buffer = await key.bundle.loadBuffer(key.name);
  final codec = await ui.instantiateImageCodecFromBuffer(buffer);
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  return image;
}
