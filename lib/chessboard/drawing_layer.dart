import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/widgets.dart';

extension DrawingOnBoard on PgnCommentShape {
  /// The colours of Lichess, which players know from there.
  static const _colors = {
    CommentShapeColor.green: Color(0xAA15781B),
    CommentShapeColor.red: Color(0xAA882020),
    CommentShapeColor.yellow: Color(0xAAE68F00),
    CommentShapeColor.blue: Color(0xAA003088),
  };

  static Color colorOf(CommentShapeColor color) => _colors[color]!;

  Shape get onBoard => from == to
      ? Circle(color: _colors[color]!, orig: from)
      : Arrow(color: _colors[color]!, orig: from, dest: to);
}

/// Tells when somebody draws on the board below it: with the right mouse button, or with anything while
/// it [isOn].
class DrawingLayer extends StatefulWidget {
  const DrawingLayer({
    super.key,
    required this.size,
    required this.orientation,
    required this.isOn,
    required this.onDraw,
    required this.child,
  });

  final double size;
  final Side orientation;
  final bool isOn;
  final void Function(Square from, Square to)? onDraw;
  final Widget child;

  @override
  State<DrawingLayer> createState() => _DrawingLayerState();
}

class _DrawingLayerState extends State<DrawingLayer> {
  ({int pointer, Square from})? _stroke;

  Square? _squareAt(Offset position) {
    final column = (position.dx / widget.size * 8).floor();
    final row = (position.dy / widget.size * 8).floor();
    if (column < 0 || column > 7 || row < 0 || row > 7) return null;
    final isWhite = widget.orientation == Side.white;
    return Square.fromCoords(File(isWhite ? column : 7 - column), Rank(isWhite ? 7 - row : row));
  }

  @override
  Widget build(BuildContext context) => Listener(
    behavior: HitTestBehavior.opaque,
    onPointerDown: (event) {
      if (widget.onDraw == null || _stroke != null) return;
      if (!widget.isOn && event.buttons != kSecondaryMouseButton) return;
      if (_squareAt(event.localPosition) case final from?) {
        _stroke = (pointer: event.pointer, from: from);
      }
    },
    onPointerUp: (event) {
      final stroke = _stroke;
      if (stroke == null || event.pointer != stroke.pointer) return;
      _stroke = null;
      // A stroke that ends next to the board is not meant.
      if (_squareAt(event.localPosition) case final to?) widget.onDraw?.call(stroke.from, to);
    },
    onPointerCancel: (event) {
      if (event.pointer == _stroke?.pointer) _stroke = null;
    },
    child: IgnorePointer(ignoring: widget.isOn, child: widget.child),
  );
}
