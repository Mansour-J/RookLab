import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:rooklab/chessboard/board_design.dart';

/// The squares of the board, with coordinates that grow with it.
///
/// chessground's own background draws them ten pixels high at any size, which is hard to read on a
/// large screen.
class BoardBackground extends ChessboardBackground {
  BoardBackground(this.design, {super.key, super.coordinates, super.orientation})
    : super(lightSquare: design.light, darkSquare: design.dark);

  final BoardDesign design;

  @override
  Widget build(BuildContext context) => BoardPictures(
    assets: design.squareImages,
    builder: (context, images) => CustomPaint(
      size: Size.infinite,
      painter: _BoardPainter(
        design,
        images: images,
        coordinates: coordinates,
        orientation: orientation,
        fontFamily: DefaultTextStyle.of(context).style.fontFamily,
      ),
    ),
  );
}

/// The rim around a board, with the coordinates on it if they are not on the squares.
class BoardRim extends StatelessWidget {
  const BoardRim(
    this.design, {
    super.key,
    required this.width,
    this.coordinates = false,
    this.orientation = Side.white,
  });

  final BoardDesign design;

  /// From the edge to the squares.
  final double width;
  final bool coordinates;
  final Side orientation;

  /// How wide it is around a board of this [size]. Letters have to fit on it.
  static double widthFor(double size) => (size / 26).clamp(12, 26);

  @override
  Widget build(BuildContext context) => BoardPictures(
    assets: design.borderImages,
    builder: (context, images) => CustomPaint(
      size: Size.infinite,
      painter: _RimPainter(
        design,
        images: images,
        width: width,
        coordinates: coordinates,
        orientation: orientation,
        fontFamily: DefaultTextStyle.of(context).style.fontFamily,
      ),
    ),
  );
}

/// Loads the pictures of a board, and builds it again when they are there.
class BoardPictures extends StatelessWidget {
  const BoardPictures({super.key, required this.assets, required this.builder});

  final Set<String> assets;

  /// The pictures that are not there yet are not in `images`.
  final Widget Function(BuildContext context, Map<String, ui.Image> images) builder;

  /// A small board does not need the full picture, and a page full of them would take hundreds of
  /// megabytes.
  static const _smallBoard = 200.0;
  static const _smallPicture = 256;

  @override
  Widget build(BuildContext context) => assets.isEmpty
      ? builder(context, const {})
      : LayoutBuilder(
          builder: (context, constraints) => _LoadedPictures(
            assets: assets,
            width: constraints.maxWidth <= _smallBoard ? _smallPicture : null,
            builder: builder,
          ),
        );
}

class _LoadedPictures extends StatefulWidget {
  const _LoadedPictures({required this.assets, required this.width, required this.builder});

  final Set<String> assets;
  final int? width;
  final Widget Function(BuildContext context, Map<String, ui.Image> images) builder;

  @override
  State<_LoadedPictures> createState() => _LoadedPicturesState();
}

class _LoadedPicturesState extends State<_LoadedPictures> {
  final _images = <String, ImageInfo>{};
  final _streams = <(ImageStream, ImageStreamListener)>[];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_streams.isEmpty) _load();
  }

  @override
  void didUpdateWidget(_LoadedPictures oldWidget) {
    super.didUpdateWidget(oldWidget);
    final hasChanged =
        oldWidget.width != widget.width ||
        oldWidget.assets.length != widget.assets.length ||
        !oldWidget.assets.containsAll(widget.assets);
    if (!hasChanged) return;
    _forget();
    _load();
  }

  void _load() {
    for (final asset in widget.assets) {
      final stream = ResizeImage.resizeIfNeeded(
        widget.width,
        null,
        AssetImage(asset),
      ).resolve(createLocalImageConfiguration(context));
      final listener = ImageStreamListener((image, isSynchronous) {
        _images.remove(asset)?.dispose();
        _images[asset] = image;
        if (!isSynchronous && mounted) setState(() {});
      });
      stream.addListener(listener);
      _streams.add((stream, listener));
    }
  }

  void _forget() {
    for (final (stream, listener) in _streams) {
      stream.removeListener(listener);
    }
    _streams.clear();
    for (final image in _images.values) {
      image.dispose();
    }
    _images.clear();
  }

  @override
  void dispose() {
    _forget();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, {
    for (final MapEntry(key: asset, value: image) in _images.entries) asset: image.image,
  });
}

/// Paints layers over [rect], if all of their pictures are there. Otherwise it paints [fallback].
void _paintLayers(
  Canvas canvas,
  Rect rect,
  List<BoardLayer> layers,
  Map<String, ui.Image> images, {
  Color? fallback,
}) {
  final isLoaded = layers.every((layer) => layer is! ImageLayer || images.containsKey(layer.asset));
  if (!isLoaded || layers.isEmpty) {
    if (fallback != null) canvas.drawRect(rect, Paint()..color = fallback);
    return;
  }
  for (final layer in layers) {
    switch (layer) {
      case SolidLayer(:final color):
        canvas.drawRect(rect, Paint()..color = color);
      case GradientLayer(:final way, :final colors):
        final gradient = LinearGradient(
          begin: way == GradientWay.vertical ? Alignment.topCenter : Alignment.topLeft,
          end: switch (way) {
            GradientWay.horizontal => Alignment.topRight,
            GradientWay.vertical => Alignment.bottomCenter,
            GradientWay.diagonal => Alignment.bottomRight,
          },
          colors: colors,
        );
        canvas.drawRect(rect, Paint()..shader = gradient.createShader(rect));
      case ImageLayer(:final asset):
        final image = images[asset]!;
        canvas.drawImageRect(
          image,
          Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
          rect,
          Paint()..filterQuality = FilterQuality.medium,
        );
    }
  }
}

TextPainter _letter(String text, double size, Color color, String? fontFamily) => TextPainter(
  text: TextSpan(
    text: text,
    style: TextStyle(
      color: color,
      fontFamily: fontFamily,
      fontSize: size,
      fontWeight: FontWeight.w700,
      height: 1,
    ),
  ),
  textDirection: TextDirection.ltr,
)..layout();

/// The number of the row [i] from the top.
String _rankAt(int i, Side orientation) => '${orientation == Side.white ? 8 - i : i + 1}';

/// The letter of the column [i] from the left.
String _fileAt(int i, Side orientation) => 'abcdefgh'[orientation == Side.white ? i : 7 - i];

class _BoardPainter extends CustomPainter {
  const _BoardPainter(
    this.design, {
    required this.images,
    required this.coordinates,
    required this.orientation,
    required this.fontFamily,
  });

  final BoardDesign design;
  final Map<String, ui.Image> images;
  final bool coordinates;
  final Side orientation;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    final square = size.shortestSide / 8;
    final isLoaded = design.squareImages.every(images.containsKey);
    if (isLoaded) _paintLayers(canvas, Offset.zero & size, design.background, images);
    final hasPlainSquares = design.isPlain || !isLoaded;
    for (var row = 0; row < 8; row++) {
      for (var column = 0; column < 8; column++) {
        final isLight = (row + column).isEven;
        _paintLayers(
          canvas,
          Rect.fromLTWH(column * square, row * square, square, square),
          hasPlainSquares ? const [] : (isLight ? design.lightSquares : design.darkSquares),
          images,
          fallback: hasPlainSquares ? (isLight ? design.light : design.dark) : null,
        );
      }
    }
    if (coordinates) _paintCoordinates(canvas, square);
  }

  void _paintCoordinates(Canvas canvas, double square) {
    final fontSize = (square * 0.2).clamp(9.0, 18.0);
    final margin = math.max(2.0, square * 0.05);
    final letters = design.letters;
    for (var i = 0; i < 8; i++) {
      // In the corners of the square that a knight, which faces left, does not cover: ranks at the
      // top right, files at the bottom left.
      final color = i.isOdd ? letters.onLight : letters.onDark;
      final rank = _letter(_rankAt(i, orientation), fontSize, color, fontFamily);
      rank.paint(canvas, Offset(8 * square - rank.width - margin, i * square + margin));
      final file = _letter(_fileAt(i, orientation), fontSize, color, fontFamily);
      file.paint(canvas, Offset(i * square + margin, 8 * square - file.height - margin));
    }
  }

  @override
  bool shouldRepaint(_BoardPainter old) =>
      old.design != design ||
      old.images.length != images.length ||
      old.images.keys.any((asset) => old.images[asset] != images[asset]) ||
      old.coordinates != coordinates ||
      old.orientation != orientation ||
      old.fontFamily != fontFamily;
}

class _RimPainter extends CustomPainter {
  const _RimPainter(
    this.design, {
    required this.images,
    required this.width,
    required this.coordinates,
    required this.orientation,
    required this.fontFamily,
  });

  final BoardDesign design;
  final Map<String, ui.Image> images;
  final double width;
  final bool coordinates;
  final Side orientation;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    _paintLayers(canvas, Offset.zero & size, design.border, images, fallback: design.borderColor);
    if (!coordinates) return;
    final square = (size.width - 2 * width) / 8;
    final fontSize = width * 0.7;
    final color = design.letters.onBorder;
    for (var i = 0; i < 8; i++) {
      final middle = width + (i + 0.5) * square;
      final rank = _letter(_rankAt(i, orientation), fontSize, color, fontFamily);
      rank.paint(canvas, Offset((width - rank.width) / 2, middle - rank.height / 2));
      final file = _letter(_fileAt(i, orientation), fontSize, color, fontFamily);
      file.paint(canvas, Offset(middle - file.width / 2, size.height - (width + file.height) / 2));
    }
  }

  @override
  bool shouldRepaint(_RimPainter old) =>
      old.design != design ||
      old.images.length != images.length ||
      old.images.keys.any((asset) => old.images[asset] != images[asset]) ||
      old.width != width ||
      old.coordinates != coordinates ||
      old.orientation != orientation ||
      old.fontFamily != fontFamily;
}
