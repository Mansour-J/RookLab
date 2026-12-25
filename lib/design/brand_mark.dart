import 'package:material_ui/material_ui.dart';

/// The RookLab logo: a laboratory flask with the battlements of a rook for a rim.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: BrandMarkPainter(
      flask: Theme.of(context).colorScheme.primary,
      liquid: BrandMarkPainter.amber,
    ),
  );
}

/// Draws the logo as large as fits. `tool/icons_test.dart` uses it to make the app icons.
class BrandMarkPainter extends CustomPainter {
  const BrandMarkPainter({
    required this.flask,
    required this.liquid,
    this.liquidBlendMode = BlendMode.srcOver,
  });

  static const amber = Color(0xFFE5B24C);

  final Color flask;
  final Color liquid;

  /// [BlendMode.clear] cuts the liquid out of the flask instead.
  final BlendMode liquidBlendMode;

  @override
  void paint(Canvas canvas, Size size) {
    // Drawn on a grid of 64 by 64, symmetrical around x = 32.
    canvas
      ..save()
      ..scale(size.width / 64, size.height / 64)
      ..drawPath(_flask, Paint()..color = flask)
      ..drawPath(
        _liquid,
        Paint()
          ..color = liquid
          ..blendMode = liquidBlendMode,
      )
      ..restore();
  }

  static final _flask = Path()
    // The battlements, from left to right.
    ..moveTo(18, 5)
    ..relativeLineTo(7, 0)
    ..relativeLineTo(0, 5)
    ..relativeLineTo(3.5, 0)
    ..relativeLineTo(0, -5)
    ..relativeLineTo(7, 0)
    ..relativeLineTo(0, 5)
    ..relativeLineTo(3.5, 0)
    ..relativeLineTo(0, -5)
    ..relativeLineTo(7, 0)
    ..relativeLineTo(0, 11)
    ..lineTo(40.5, 21)
    // Down the neck and the right side, along the bottom, and up again.
    ..lineTo(40.5, 30)
    ..lineTo(53.4, 51.4)
    ..quadraticBezierTo(57.6, 59, 49.5, 59)
    ..lineTo(14.5, 59)
    ..quadraticBezierTo(6.4, 59, 10.6, 51.4)
    ..lineTo(23.5, 30)
    ..lineTo(23.5, 21)
    ..lineTo(18, 16)
    ..close();

  static final _liquid = Path()
    ..moveTo(21.4, 42)
    ..lineTo(42.6, 42)
    ..lineTo(48.9, 52.4)
    ..quadraticBezierTo(50.4, 55, 47.6, 55)
    ..lineTo(16.4, 55)
    ..quadraticBezierTo(13.6, 55, 15.1, 52.4)
    ..close();

  @override
  bool shouldRepaint(BrandMarkPainter old) =>
      old.flask != flask || old.liquid != liquid || old.liquidBlendMode != liquidBlendMode;
}
