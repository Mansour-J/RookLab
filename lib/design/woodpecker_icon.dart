import 'package:flutter/widgets.dart';

/// A woodpecker at a trunk, in the size and the colour of the icons around it.
class WoodpeckerIcon extends StatelessWidget {
  const WoodpeckerIcon({super.key, this.size});

  final double? size;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    return CustomPaint(
      size: Size.square(size ?? theme.size ?? 24),
      painter: _WoodpeckerPainter(theme.color ?? const Color(0xFF000000)),
    );
  }
}

class _WoodpeckerPainter extends CustomPainter {
  const _WoodpeckerPainter(this.color);

  final Color color;

  /// In a square of 24 by 24, like the other icons.
  static final _shape = Path()
    ..fillType = PathFillType.nonZero
    // The trunk.
    ..addRRect(RRect.fromLTRBR(19.4, 2, 22, 22, const Radius.circular(0.6)))
    // The bird: from the tip of its beak over the crest and the back to the tail, and up again.
    ..moveTo(19, 7.6)
    ..lineTo(13.6, 6)
    ..cubicTo(12.9, 4.4, 11.3, 3.3, 9.4, 3.2)
    ..cubicTo(7.9, 3.1, 6.2, 2.6, 4.6, 1.9)
    ..cubicTo(5, 3.6, 5.9, 5, 7.2, 5.9)
    ..cubicTo(7, 7.4, 6.3, 8.7, 5.6, 10.2)
    ..cubicTo(4.4, 12.8, 4.2, 15.2, 4.9, 17.4)
    ..lineTo(3.4, 22.2)
    ..lineTo(7.6, 19.2)
    ..cubicTo(11.4, 18.4, 14, 15.4, 14.2, 11.6)
    ..cubicTo(14.25, 10.6, 14.1, 9.7, 13.9, 8.8)
    ..close()
    // The foot. It goes round in the same direction, or there would be a hole where it meets the bird.
    ..addPolygon(const [
      Offset(11.4, 16.2),
      Offset(19.6, 15),
      Offset(19.6, 13.4),
      Offset(12.2, 14.6),
    ], true);

  static final _icon = Path.combine(
    PathOperation.difference,
    _shape,
    Path()..addOval(Rect.fromCircle(center: const Offset(11.3, 6.3), radius: 0.85)),
  );

  @override
  void paint(Canvas canvas, Size size) => canvas
    ..scale(size.width / 24)
    ..drawPath(_icon, Paint()..color = color);

  @override
  bool shouldRepaint(_WoodpeckerPainter old) => old.color != color;
}
