import 'package:material_ui/material_ui.dart';

/// A small round sign that says something about a square. It has a [text] or an [icon].
@immutable
final class BoardSign {
  const BoardSign.text(String this.text, this.color) : icon = null;

  const BoardSign.icon(IconData this.icon, this.color) : text = null;

  final String? text;
  final IconData? icon;
  final Color color;
}

/// Fills the space it gets. What it says has to be said in words as well.
class SignView extends StatelessWidget {
  const SignView(this.sign, {super.key});

  final BoardSign sign;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _SignPainter(sign, DefaultTextStyle.of(context).style.fontFamily),
    size: Size.infinite,
  );
}

class _SignPainter extends CustomPainter {
  const _SignPainter(this.sign, this.fontFamily);

  final BoardSign sign;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    final radius = size.shortestSide / 2;
    final center = size.center(Offset.zero);
    // Dark around white, so that it stands out on every square and on every piece.
    for (final (part, color) in [
      (1.0, const Color(0xB3000000)),
      (0.94, Colors.white),
      (0.82, sign.color),
    ]) {
      canvas.drawCircle(center, radius * part, Paint()..color = color);
    }
    final icon = sign.icon;
    final painter = TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: icon == null ? sign.text : String.fromCharCode(icon.codePoint),
        style: TextStyle(
          color: Colors.white,
          fontFamily: icon == null ? fontFamily : icon.fontFamily,
          package: icon?.fontPackage,
          fontWeight: FontWeight.w800,
          fontSize:
              radius *
              switch (sign.text) {
                null => 1.25,
                String(length: 1) => 1.45,
                _ => 1.15,
              },
          height: 1,
        ),
      ),
    )..layout();
    painter
      ..paint(canvas, center - painter.size.center(Offset.zero))
      ..dispose();
  }

  @override
  bool shouldRepaint(_SignPainter old) => old.sign != sign || old.fontFamily != fontFamily;
}
