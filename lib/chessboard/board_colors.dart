import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/painting.dart';
import 'package:rooklab/chessboard/board_background.dart';

/// The colours of the squares, and of what is marked on them.
enum BoardColors {
  petrol(light: Color(0xFFDFE6E2), dark: Color(0xFF5F8787)),
  walnut(light: Color(0xFFEEE1CB), dark: Color(0xFFA27851), mark: Color(0xFF9DB53F)),
  blue(light: Color(0xFFE1E8EF), dark: Color(0xFF6484A6)),
  green(light: Color(0xFFE8EBDD), dark: Color(0xFF6F8B61)),
  plum(light: Color(0xFFE9E2EA), dark: Color(0xFF8B7A9C)),
  grey(light: Color(0xFFE8E8E6), dark: Color(0xFF848482)),
  marble(light: Color(0xFFF1ECE0), dark: Color(0xFF8C8577)),
  slate(light: Color(0xFFDDE3EA), dark: Color(0xFF6A798B)),
  sand(light: Color(0xFFF4E8CB), dark: Color(0xFF9B7A49), mark: Color(0xFF9DB53F)),
  cherry(light: Color(0xFFF2E1D7), dark: Color(0xFFA5644F), mark: Color(0xFF9DB53F));

  const BoardColors({required this.light, required this.dark, this.mark = const Color(0xFFE5B24C)});

  final Color light;
  final Color dark;

  /// Laid over the squares of the last move and of the selected piece.
  final Color mark;

  /// These colours in the form that chessground wants. Always the same object, so that it can tell that
  /// nothing changed.
  ChessboardColorScheme get scheme => _schemes[this] ??= ChessboardColorScheme(
    lightSquare: light,
    darkSquare: dark,
    background: BoardBackground(lightSquare: light, darkSquare: dark),
    whiteCoordBackground: BoardBackground(lightSquare: light, darkSquare: dark, coordinates: true),
    blackCoordBackground: BoardBackground(
      lightSquare: light,
      darkSquare: dark,
      coordinates: true,
      orientation: Side.black,
    ),
    lastMove: HighlightDetails(solidColor: mark.withAlpha(0x80)),
    selected: HighlightDetails(solidColor: mark.withAlpha(0x99)),
    validMoves: _target,
    validPremoves: _target,
  );

  static final _schemes = <BoardColors, ChessboardColorScheme>{};

  /// Marks the squares that the selected piece can go to.
  static const _target = Color(0x5210302F);
}
