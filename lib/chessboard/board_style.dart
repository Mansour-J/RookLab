import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';

/// How the board looks.
///
/// This is the only place that refers to artwork from chessground. The package names many more
/// piece sets than we ship, because not all of them are freely licensed, and naming one that is not
/// there fails at run time. See `tool/vendor_chessground.dart`.
abstract final class BoardStyle {
  static const PieceAssets pieces = PieceSet.meridaAssets;

  static const ChessboardColorScheme colors = ChessboardColorScheme(
    lightSquare: _light,
    darkSquare: _dark,
    background: BoardBackground(lightSquare: _light, darkSquare: _dark),
    whiteCoordBackground: BoardBackground(
      lightSquare: _light,
      darkSquare: _dark,
      coordinates: true,
    ),
    blackCoordBackground: BoardBackground(
      lightSquare: _light,
      darkSquare: _dark,
      coordinates: true,
      orientation: Side.black,
    ),
    lastMove: HighlightDetails(solidColor: Color(0x80E5B24C)),
    selected: HighlightDetails(solidColor: Color(0x99E5B24C)),
    validMoves: Color(0x5210302F),
    validPremoves: Color(0x5210302F),
  );

  /// Loads the pieces, so that the first board to appear is complete.
  static Future<void> loadPieces() {
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    // The images hold 128 pixels per unit of pixel ratio. A square can be larger than that on a
    // big monitor, which usually has a ratio of 1.
    final pixelRatio = math.max(2.0, view?.devicePixelRatio ?? 1);
    return ChessgroundImages.instance.loadAll(pieces, devicePixelRatio: pixelRatio);
  }

  static const _light = Color(0xFFDFE6E2);
  static const _dark = Color(0xFF5F8787);
}

/// The squares of the board, with coordinates that grow with it.
///
/// chessground's own background draws them ten pixels high at any size, which is hard to read on a
/// large screen.
class BoardBackground extends ChessboardBackground {
  const BoardBackground({
    super.key,
    super.coordinates,
    super.orientation,
    required super.lightSquare,
    required super.darkSquare,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.infinite,
    painter: _BoardPainter(
      lightSquare: lightSquare,
      darkSquare: darkSquare,
      coordinates: coordinates,
      orientation: orientation,
      fontFamily: DefaultTextStyle.of(context).style.fontFamily,
    ),
  );
}

class _BoardPainter extends CustomPainter {
  const _BoardPainter({
    required this.lightSquare,
    required this.darkSquare,
    required this.coordinates,
    required this.orientation,
    required this.fontFamily,
  });

  final Color lightSquare;
  final Color darkSquare;
  final bool coordinates;
  final Side orientation;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    final square = size.shortestSide / 8;
    canvas.drawRect(Offset.zero & size, Paint()..color = lightSquare);
    final dark = Paint()..color = darkSquare;
    for (var row = 0; row < 8; row++) {
      for (var column = 1 - row % 2; column < 8; column += 2) {
        canvas.drawRect(Rect.fromLTWH(column * square, row * square, square, square), dark);
      }
    }
    if (coordinates) _paintCoordinates(canvas, square);
  }

  void _paintCoordinates(Canvas canvas, double square) {
    final fontSize = (square * 0.2).clamp(9.0, 18.0);
    final margin = math.max(2.0, square * 0.05);
    for (var i = 0; i < 8; i++) {
      final isWhite = orientation == Side.white;
      // In the corners of the square that a knight, which faces left, does not cover: ranks at the
      // top right, files at the bottom left.
      final rank = _label('${isWhite ? 8 - i : i + 1}', fontSize, onLight: i.isOdd);
      rank.paint(canvas, Offset(8 * square - rank.width - margin, i * square + margin));
      final file = _label('abcdefgh'[isWhite ? i : 7 - i], fontSize, onLight: i.isOdd);
      file.paint(canvas, Offset(i * square + margin, 8 * square - file.height - margin));
    }
  }

  TextPainter _label(String text, double fontSize, {required bool onLight}) => TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        color: onLight ? darkSquare : lightSquare,
        fontFamily: fontFamily,
        fontSize: fontSize,
        fontWeight: FontWeight.w700,
        height: 1,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  bool shouldRepaint(_BoardPainter old) =>
      old.lightSquare != lightSquare ||
      old.darkSquare != darkSquare ||
      old.coordinates != coordinates ||
      old.orientation != orientation ||
      old.fontFamily != fontFamily;
}
