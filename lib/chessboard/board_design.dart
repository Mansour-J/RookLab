import 'dart:ui';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chessboard/board_background.dart';
import 'package:rooklab/chessboard/sharechess.dart';

/// What boards have in common, to find one among many.
enum BoardGroup {
  /// Our own.
  rooklab,
  wood,
  leather,
  clouds,
  ground,
  patterns,
  colors,

  /// Two shades of one colour, for pieces that stand out by themselves.
  single,
  gradients,
  halloween,
}

/// Something that is painted over a square, a board or a border.
sealed class BoardLayer {
  const BoardLayer();
}

class SolidLayer extends BoardLayer {
  const SolidLayer(this.color);

  final Color color;
}

enum GradientWay { horizontal, vertical, diagonal }

class GradientLayer extends BoardLayer {
  const GradientLayer(this.way, this.colors);

  final GradientWay way;

  /// At the same distance from each other.
  final List<Color> colors;
}

class ImageLayer extends BoardLayer {
  const ImageLayer(this.asset);

  final String asset;
}

/// The colours of the coordinates.
class BoardLetters {
  const BoardLetters({required this.onLight, required this.onDark, required this.onBorder});

  final Color onLight;
  final Color onDark;
  final Color onBorder;
}

/// How a board looks, without its pieces.
class BoardDesign {
  const BoardDesign({
    required this.name,
    required String this.label,
    required this.group,
    required this.light,
    required this.dark,
    required this.mark,
    required this.background,
    required this.lightSquares,
    required this.darkSquares,
    required this.border,
    required BoardLetters this._letters,
  });

  /// One of our own, in two plain colours.
  const BoardDesign._plain(
    this.name, {
    required this.light,
    required this.dark,
    this.mark = const Color(0xFFE5B24C),
  }) : label = null,
       group = BoardGroup.rooklab,
       background = const [],
       lightSquares = const [],
       darkSquares = const [],
       border = const [],
       _letters = null;

  static const petrol = BoardDesign._plain(
    'petrol',
    light: Color(0xFFDFE6E2),
    dark: Color(0xFF5F8787),
  );
  static const walnut = BoardDesign._plain(
    'walnut',
    light: Color(0xFFEEE1CB),
    dark: Color(0xFFA27851),
    mark: Color(0xFF9DB53F),
  );
  static const blue = BoardDesign._plain('blue', light: Color(0xFFE1E8EF), dark: Color(0xFF6484A6));
  static const green = BoardDesign._plain(
    'green',
    light: Color(0xFFE8EBDD),
    dark: Color(0xFF6F8B61),
  );
  static const plum = BoardDesign._plain('plum', light: Color(0xFFE9E2EA), dark: Color(0xFF8B7A9C));
  static const grey = BoardDesign._plain('grey', light: Color(0xFFE8E8E6), dark: Color(0xFF848482));
  static const marble = BoardDesign._plain(
    'marble',
    light: Color(0xFFF1ECE0),
    dark: Color(0xFF8C8577),
  );
  static const slate = BoardDesign._plain(
    'slate',
    light: Color(0xFFDDE3EA),
    dark: Color(0xFF6A798B),
  );
  static const sand = BoardDesign._plain(
    'sand',
    light: Color(0xFFF4E8CB),
    dark: Color(0xFF9B7A49),
    mark: Color(0xFF9DB53F),
  );
  static const cherry = BoardDesign._plain(
    'cherry',
    light: Color(0xFFF2E1D7),
    dark: Color(0xFFA5644F),
    mark: Color(0xFF9DB53F),
  );

  static const own = [petrol, walnut, blue, green, plum, grey, marble, slate, sand, cherry];

  static const values = [...own, ...sharechessBoards];

  /// What it is stored under. Changing one loses the setting for everybody who chose it.
  final String name;

  /// A proper name, so there is nothing to translate. Our own boards have none: those are named after
  /// colours.
  final String? label;

  final BoardGroup group;

  /// The colour of the squares. Where they have a pattern this is the average, for what is drawn next to
  /// a board, and until the pictures are there.
  final Color light;
  final Color dark;

  /// Laid over the squares of the last move and of the selected piece.
  final Color mark;

  /// Behind all squares. Some textures have the squares in them.
  final List<BoardLayer> background;
  final List<BoardLayer> lightSquares;
  final List<BoardLayer> darkSquares;

  /// Around the board. Empty if it is plain.
  final List<BoardLayer> border;

  final BoardLetters? _letters;

  BoardLetters get letters =>
      _letters ?? BoardLetters(onLight: dark, onDark: light, onBorder: light);

  /// The colour of a plain border, which has to be darker than the squares next to it.
  Color get borderColor => Color.lerp(dark, const Color(0xFF000000), 0.42)!;

  bool get isPlain => background.isEmpty && lightSquares.isEmpty && darkSquares.isEmpty;

  /// The pictures that the squares need.
  Set<String> get squareImages => _imagesOf([...background, ...lightSquares, ...darkSquares]);

  Set<String> get borderImages => _imagesOf(border);

  static Set<String> _imagesOf(List<BoardLayer> layers) => {
    for (final layer in layers)
      if (layer is ImageLayer) layer.asset,
  };

  /// This in the form that chessground wants. Always the same object, so that it can tell that nothing
  /// changed.
  ChessboardColorScheme get scheme => _schemes[name] ??= ChessboardColorScheme(
    lightSquare: light,
    darkSquare: dark,
    background: BoardBackground(this),
    whiteCoordBackground: BoardBackground(this, coordinates: true),
    blackCoordBackground: BoardBackground(this, coordinates: true, orientation: Side.black),
    lastMove: HighlightDetails(solidColor: _marked(0x80)),
    selected: HighlightDetails(solidColor: _marked(0x99)),
    validMoves: _target,
    validPremoves: _target,
  );

  static final _schemes = <String, ChessboardColorScheme>{};

  /// Boards that were made elsewhere say themselves how much of the square is still seen.
  Color _marked(int alpha) => mark.a < 1 ? mark : mark.withAlpha(alpha);

  /// Marks the squares that the selected piece can go to. On some boards even the light squares are dark.
  Color get _target => (light.computeLuminance() + dark.computeLuminance()) / 2 > 0.12
      ? const Color(0x5210302F)
      : const Color(0x66FFFFFF);
}
