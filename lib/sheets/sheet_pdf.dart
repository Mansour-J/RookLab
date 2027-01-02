import 'dart:typed_data';

import 'package:dartchess/dartchess.dart' show Piece;
import 'package:flutter/rendering.dart' show Matrix4;
import 'package:pdf/pdf.dart';
import 'package:rooklab/sheets/piece_shapes.dart';
import 'package:rooklab/sheets/sheet_fonts.dart';
import 'package:rooklab/sheets/sheet_page.dart';

/// Writes [pages] as a PDF.
Future<Uint8List> writeSheet(List<SheetPage> pages, {required SheetFonts fonts, String? title}) {
  final document = PdfDocument();
  PdfInfo(document, title: title, creator: 'RookLab');
  final writer = _Writer(document, fonts);
  for (final page in pages) {
    writer.write(page);
  }
  return document.save();
}

class _Writer {
  _Writer(this._document, this._fonts);

  final PdfDocument _document;
  final SheetFonts _fonts;

  late final _letters = PdfTtfFont(_document, _fonts.letters.bytes);
  late final _figurines = PdfTtfFont(_document, _fonts.figurines.bytes);
  final _pictures = <String, PdfImage>{};

  void write(SheetPage page) {
    // A PDF counts from the bottom.
    final height = page.size.height;
    final graphics = PdfPage(
      _document,
      pageFormat: PdfPageFormat(page.size.width, height),
    ).getGraphics();
    for (final mark in page.marks) {
      switch (mark) {
        case final SheetText text:
          _writeText(graphics, text, height);
        case SheetBox(:final rect, :final fill, :final stroke):
          graphics
            ..setFillColor(_grey(fill ?? 1))
            ..setStrokeColor(_grey(0))
            ..setLineWidth(stroke)
            ..drawRect(rect.left, height - rect.bottom, rect.width, rect.height);
          if (fill == null) {
            graphics.strokePath();
          } else if (stroke == 0) {
            graphics.fillPath();
          } else {
            graphics.fillAndStrokePath();
          }
        case SheetLine(:final from, :final to, :final width, :final grey):
          graphics
            ..setStrokeColor(_grey(grey))
            ..setLineWidth(width)
            ..drawLine(from.dx, height - from.dy, to.dx, height - to.dy)
            ..strokePath();
        case SheetPiece(:final piece, :final square):
          final scale = square.width / PieceShape.grid;
          graphics
            ..saveContext()
            ..setTransform(
              Matrix4.translationValues(square.left, height - square.top, 0)
                ..multiply(Matrix4.diagonal3Values(scale, -scale, 1)),
            );
          _writePiece(graphics, piece);
          graphics.restoreContext();
      }
    }
  }

  void _writePiece(PdfGraphics graphics, Piece piece) {
    graphics
      ..setLineWidth(PieceShape.strokeWidth)
      ..setLineCap(PdfLineCap.round)
      ..setLineJoin(PdfLineJoin.round);
    for (final PieceShape(:path, :fill, :stroke) in shapesOf(piece)) {
      if (fill != null) graphics.setFillColor(_grey(fill));
      if (stroke != null) graphics.setStrokeColor(_grey(stroke));
      graphics.drawShape(path);
      if (fill == null) {
        graphics.strokePath();
      } else if (stroke == null) {
        graphics.fillPath();
      } else {
        graphics.fillAndStrokePath();
      }
    }
  }

  void _writeText(PdfGraphics graphics, SheetText mark, double height) {
    final SheetText(:text, :start, :size, :isBold, :grey) = mark;
    final runs = _fonts.runsOf(text);
    if (runs == null) {
      final word = _fonts.drawn[text]!;
      final picture = _pictures[text] ??= PdfImage(
        _document,
        image: word.pixels,
        width: word.pixelWidth,
        height: word.pixelHeight,
      );
      graphics.drawImage(
        picture,
        start.dx,
        height - start.dy - (word.height - word.ascent) * size,
        word.width * size,
        word.height * size,
      );
      return;
    }
    graphics
      ..saveContext()
      ..setColor(_grey(grey));
    if (isBold) graphics.setLineWidth(size * SheetText.boldness);
    var x = start.dx;
    for (final (text: run, :font) in runs) {
      graphics.drawString(
        identical(font, _fonts.letters) ? _letters : _figurines,
        size,
        run,
        x,
        height - start.dy,
        mode: isBold ? PdfTextRenderingMode.fillAndStroke : PdfTextRenderingMode.fill,
      );
      x += _fonts.widthOf(run, size);
    }
    graphics.restoreContext();
  }

  static PdfColor _grey(double grey) => PdfColor(grey, grey, grey);
}
