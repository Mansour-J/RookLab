import 'package:dartchess/dartchess.dart' show Piece;
import 'package:flutter/rendering.dart';
import 'package:path_parsing/path_parsing.dart';
import 'package:rooklab/sheets/piece_shapes.dart';
import 'package:rooklab/sheets/sheet_page.dart';

/// Shows a page on the screen as it will be on paper.
class SheetPainter extends CustomPainter {
  const SheetPainter(this.page);

  final SheetPage page;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / page.size.width)
      ..drawRect(Offset.zero & page.size, Paint()..color = _grey(1));
    for (final mark in page.marks) {
      switch (mark) {
        case final SheetText text:
          _paintText(canvas, text);
        case SheetBox(:final rect, :final fill, :final stroke):
          if (fill != null) canvas.drawRect(rect, Paint()..color = _grey(fill));
          if (stroke > 0) canvas.drawRect(rect, _line(0, stroke));
        case SheetLine(:final from, :final to, :final width, :final grey):
          canvas.drawLine(from, to, _line(grey, width));
        case SheetPiece(:final piece, :final square):
          canvas
            ..save()
            ..translate(square.left, square.top)
            ..scale(square.width / PieceShape.grid);
          paintPiece(canvas, piece);
          canvas.restore();
      }
    }
    canvas.restore();
  }

  void _paintText(Canvas canvas, SheetText mark) {
    final SheetText(:text, :start, :size, :isBold, :grey) = mark;
    // As in the PDF, an outline makes the letters bolder. So they are as wide as the others.
    for (final paint in [
      Paint()..color = _grey(grey),
      if (isBold) _line(grey, size * SheetText.boldness),
    ]) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: TextStyle(
            foreground: paint,
            fontFamily: 'AtkinsonHyperlegibleNext',
            fontFamilyFallback: const ['RookLabFigurines'],
            fontSize: size,
            // Nor does it move some letters closer to each other.
            fontFeatures: const [FontFeature.disable('kern'), FontFeature.disable('liga')],
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final baseline = painter.computeDistanceToActualBaseline(TextBaseline.alphabetic);
      painter
        ..paint(canvas, start - Offset(0, baseline))
        ..dispose();
    }
  }

  @override
  bool shouldRepaint(SheetPainter old) => old.page != page;
}

/// Draws [piece] on a square of [PieceShape.grid] by [PieceShape.grid].
void paintPiece(Canvas canvas, Piece piece) {
  for (final (index, PieceShape(:fill, :stroke)) in shapesOf(piece).indexed) {
    final path = (_paths[piece] ??= [
      for (final shape in shapesOf(piece)) _read(shape.path),
    ])[index];
    if (fill != null) canvas.drawPath(path, Paint()..color = _grey(fill));
    if (stroke != null) canvas.drawPath(path, _line(stroke, PieceShape.strokeWidth));
  }
}

final _paths = <Piece, List<Path>>{};

Path _read(String text) {
  final path = _PathWriter();
  writeSvgPathDataToPath(text, path);
  return path.path;
}

class _PathWriter extends PathProxy {
  final path = Path();

  @override
  void moveTo(double x, double y) => path.moveTo(x, y);

  @override
  void lineTo(double x, double y) => path.lineTo(x, y);

  @override
  void cubicTo(double x1, double y1, double x2, double y2, double x3, double y3) =>
      path.cubicTo(x1, y1, x2, y2, x3, y3);

  @override
  void close() => path.close();
}

Paint _line(double grey, double width) => Paint()
  ..color = _grey(grey)
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

Color _grey(double grey) => Color.from(alpha: 1, red: grey, green: grey, blue: grey);
