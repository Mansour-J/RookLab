import 'package:dartchess/dartchess.dart' show Piece;
import 'package:flutter/painting.dart' show Offset, Rect, Size;

/// A page of a sheet as a list of what is on it. So the preview and the PDF show exactly the same.
///
/// Everything is measured in points, of which an inch has 72, from the top left corner.
final class SheetPage {
  const SheetPage(this.size, this.marks);

  final Size size;
  final List<SheetMark> marks;
}

/// Something on a page. Colours are greys, from 0 for black to 1 for white, because it is meant for a printer.
sealed class SheetMark {
  const SheetMark();
}

final class SheetText extends SheetMark {
  const SheetText(
    this.text, {
    required this.start,
    required this.size,
    this.isBold = false,
    this.grey = 0,
  });

  final String text;

  /// The left end of the line that the letters stand on.
  final Offset start;
  final double size;

  /// There is only one weight in the font. An outline makes the letters bolder.
  final bool isBold;

  /// How thick that outline is, in parts of the [size].
  static const boldness = 0.035;

  final double grey;
}

final class SheetBox extends SheetMark {
  const SheetBox(this.rect, {this.fill, this.stroke = 0});

  final Rect rect;
  final double? fill;

  /// How thick the black line around it is.
  final double stroke;
}

final class SheetLine extends SheetMark {
  const SheetLine(this.from, this.to, {this.width = 0.5, this.grey = 0});

  final Offset from;
  final Offset to;
  final double width;
  final double grey;
}

final class SheetPiece extends SheetMark {
  const SheetPiece(this.piece, this.square);

  final Piece piece;

  /// Where the square is that it stands on.
  final Rect square;
}
