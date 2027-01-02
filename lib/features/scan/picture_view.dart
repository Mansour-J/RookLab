import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' show Side, SquareSet;
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/editor_board.dart';
import 'package:rooklab/features/scan/flat_board.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Lines that can be seen on any picture.
const _line = Color(0xFFFFC107);
const _edge = Color(0xFF1B1B1B);

Path _outline(List<Offset> corners) => Path()..addPolygon(corners, true);

void _drawLine(Canvas canvas, Path path, double width) {
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeJoin = StrokeJoin.round;
  canvas
    ..drawPath(
      path,
      paint
        ..color = _edge
        ..strokeWidth = width * 2,
    )
    ..drawPath(
      path,
      paint
        ..color = _line
        ..strokeWidth = width,
    );
}

/// A whole picture as large as there is room for, with something on it.
class _WholePicture extends StatelessWidget {
  const _WholePicture(this.image, {required this.builder});

  final ui.Image image;

  /// Gets how much larger the picture is than it is in pixels.
  final Widget Function(double scale, Widget picture) builder;

  @override
  Widget build(BuildContext context) => Center(
    child: AspectRatio(
      aspectRatio: image.width / image.height,
      child: LayoutBuilder(
        builder: (context, constraints) => builder(
          constraints.maxWidth / image.width,
          RawImage(image: image, fit: BoxFit.fill, filterQuality: FilterQuality.medium),
        ),
      ),
    ),
  );
}

/// A picture with lines around the boards in it. A tap on one chooses it.
class BoardsInPicture extends StatelessWidget {
  const BoardsInPicture({
    super.key,
    required this.image,
    required this.boards,
    this.chosen,
    required this.onChosen,
  });

  final ui.Image image;

  /// The corners of each.
  final List<List<Offset>> boards;

  /// The ones that stand out. Null if there is no difference between them.
  final Set<int>? chosen;

  final ValueChanged<int> onChosen;

  @override
  Widget build(BuildContext context) => _WholePicture(
    image,
    builder: (scale, picture) {
      final outlines = [
        for (final corners in boards) _outline([for (final it in corners) it * scale]),
      ];
      return GestureDetector(
        // Everybody else has the list of boards.
        excludeFromSemantics: true,
        onTapUp: (tap) {
          final index = outlines.indexWhere((it) => it.contains(tap.localPosition));
          if (index >= 0) onChosen(index);
        },
        child: CustomPaint(
          foregroundPainter: _Outlines(
            chosen: [
              for (final (index, outline) in outlines.indexed)
                if (chosen?.contains(index) ?? true) outline,
            ],
            others: [
              for (final (index, outline) in outlines.indexed)
                if (!(chosen?.contains(index) ?? true)) outline,
            ],
          ),
          child: picture,
        ),
      );
    },
  );
}

class _Outlines extends CustomPainter {
  const _Outlines({required this.chosen, required this.others});

  final List<Path> chosen;
  final List<Path> others;

  @override
  void paint(Canvas canvas, Size size) {
    for (final outline in others) {
      canvas.drawPath(outline, Paint()..color = const Color(0x80000000));
    }
    for (final outline in chosen) {
      _drawLine(canvas, outline, 3);
    }
  }

  @override
  bool shouldRepaint(_Outlines oldDelegate) =>
      oldDelegate.chosen != chosen || oldDelegate.others != others;
}

/// A picture in which the user draws a box around a board.
class BoxInPicture extends StatefulWidget {
  const BoxInPicture({
    super.key,
    required this.image,
    required this.corners,
    required this.onChanged,
  });

  final ui.Image image;

  /// Of the box, in the pixels of the picture, from the top left around clockwise.
  final List<Offset> corners;

  final ValueChanged<List<Offset>> onChanged;

  /// Where it is at first: in the middle, and as large as possible.
  static List<Offset> first(ui.Image image) {
    final size = Size(image.width.toDouble(), image.height.toDouble());
    final side = size.shortestSide * 0.8;
    return _cornersOf(Rect.fromCenter(center: size.center(Offset.zero), width: side, height: side));
  }

  static List<Offset> _cornersOf(Rect box) => [
    box.topLeft,
    box.topRight,
    box.bottomRight,
    box.bottomLeft,
  ];

  @override
  State<BoxInPicture> createState() => _BoxInPictureState();
}

class _BoxInPictureState extends State<BoxInPicture> {
  /// The corner that is being pulled. Null while a new box is drawn.
  int? _corner;

  /// Where the new box begins.
  Offset _start = Offset.zero;

  /// How near to a corner somebody has to be to pull it, on the screen.
  static const _reach = 32.0;

  void _begin(Offset place, double scale) {
    final distances = [for (final it in widget.corners) (it * scale - place).distance];
    final nearest = distances.reduce(math.min);
    _corner = nearest <= _reach ? distances.indexOf(nearest) : null;
    _start = place / scale;
  }

  void _pull(Offset place, double scale) {
    final inPicture = Offset(
      (place.dx / scale).clamp(0, widget.image.width.toDouble()),
      (place.dy / scale).clamp(0, widget.image.height.toDouble()),
    );
    final corners = switch (_corner) {
      final corner? => [...widget.corners]..[corner] = inPicture,
      null => BoxInPicture._cornersOf(Rect.fromPoints(_start, inPicture)),
    };
    // Without this, a board could be as narrow as a line, or turned over.
    if (_isBox(corners)) widget.onChanged(corners);
  }

  /// Whether one goes around the [corners] clockwise, and none of them is too near to its neighbours.
  bool _isBox(List<Offset> corners) {
    final smallest = math.min(widget.image.width, widget.image.height) * 0.04;
    for (var i = 0; i < 4; i++) {
      final here = corners[(i + 1) % 4] - corners[i];
      final next = corners[(i + 2) % 4] - corners[(i + 1) % 4];
      if (here.distance < smallest) return false;
      final height = (here.dx * next.dy - here.dy * next.dx) / here.distance;
      if (height < smallest) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => _WholePicture(
    widget.image,
    builder: (scale, picture) => GestureDetector(
      excludeFromSemantics: true,
      dragStartBehavior: DragStartBehavior.down,
      onPanStart: (drag) => _begin(drag.localPosition, scale),
      onPanUpdate: (drag) => _pull(drag.localPosition, scale),
      child: CustomPaint(
        foregroundPainter: _Box([for (final it in widget.corners) it * scale]),
        child: picture,
      ),
    ),
  );
}

class _Box extends CustomPainter {
  const _Box(this.corners);

  final List<Offset> corners;

  @override
  void paint(Canvas canvas, Size size) {
    final box = _outline(corners);
    canvas.drawPath(
      Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), box),
      Paint()..color = const Color(0x80000000),
    );
    _drawLine(canvas, box, 2);
    for (final corner in corners) {
      canvas
        ..drawCircle(corner, 11, Paint()..color = _edge)
        ..drawCircle(corner, 9, Paint()..color = _line);
    }
  }

  @override
  bool shouldRepaint(_Box oldDelegate) => oldDelegate.corners != corners;
}

/// The board at the [corners] of a picture, as if seen from above, so that it can be compared square by square. A tap
/// shows the whole picture.
class FlatBoard extends StatelessWidget {
  const FlatBoard({
    super.key,
    required this.image,
    required this.corners,
    required this.ringed,
    required this.bottom,
  });

  final ui.Image image;
  final List<Offset> corners;

  /// The squares to look at.
  final SquareSet ringed;

  final Side bottom;

  void _showWhole(BuildContext context) => showDialog<void>(
    context: context,
    builder: (_) => _PictureDialog(image: image, corners: corners),
  );

  @override
  Widget build(BuildContext context) {
    final label = AppLocalizations.of(context).scanWholePicture;
    return Semantics(
      button: true,
      label: label,
      onTap: () => _showWhole(context),
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        child: Material(
          clipBehavior: Clip.antiAlias,
          borderRadius: const BorderRadius.all(Radius.circular(6)),
          child: CustomPaint(
            painter: _FlatBoard(image, corners),
            foregroundPainter: _FlatRings(ringed, orientation: bottom),
            child: InkWell(onTap: () => _showWhole(context), child: const SizedBox.expand()),
          ),
        ),
      ),
    );
  }
}

class _FlatBoard extends CustomPainter {
  const _FlatBoard(this.image, this.corners);

  final ui.Image image;
  final List<Offset> corners;

  @override
  void paint(Canvas canvas, Size size) => paintFlat(canvas, image, corners, size.shortestSide);

  @override
  bool shouldRepaint(_FlatBoard oldDelegate) =>
      oldDelegate.image != image || oldDelegate.corners != corners;
}

/// Rings at the same places as on the board beside it.
class _FlatRings extends SquareRings {
  const _FlatRings(super.squares, {required super.orientation});

  @override
  void paint(Canvas canvas, Size size) {
    final board = boardIn(size.shortestSide);
    canvas
      ..save()
      ..translate(board.left, board.top);
    super.paint(canvas, board.size);
    canvas.restore();
  }
}

/// The whole picture, which can be enlarged.
class _PictureDialog extends StatelessWidget {
  const _PictureDialog({required this.image, required this.corners});

  final ui.Image image;
  final List<Offset> corners;

  @override
  Widget build(BuildContext context) => Dialog.fullscreen(
    child: Scaffold(
      appBar: AppBar(leading: const CloseButton()),
      body: SafeArea(
        child: InteractiveViewer(
          maxScale: 8,
          child: BoardsInPicture(
            image: image,
            boards: [corners],
            onChosen: (_) => Navigator.pop(context),
          ),
        ),
      ),
    ),
  );
}
