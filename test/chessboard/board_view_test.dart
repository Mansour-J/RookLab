import 'package:chessground/chessground.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/app.dart';

void main() {
  for (final pixelRatio in [1.0, 1.25, 1.5, 2.0, 2.625, 3.0]) {
    testWidgets('squares start on whole pixels at a pixel ratio of $pixelRatio', (tester) async {
      await tester.startApp();
      for (final window in const [
        Size(1264, 681),
        Size(1265, 682),
        Size(1919, 1007),
        Size(411, 731),
      ]) {
        tester.view
          ..devicePixelRatio = pixelRatio
          ..physicalSize = window * pixelRatio;
        await tester.pumpAndSettle();
        final board = tester.getRect(find.byType(Chessboard));
        for (final (edge, length) in [
          ('left', board.left),
          ('top', board.top),
          ('square', board.width / 8),
        ]) {
          final pixels = length * pixelRatio;
          expect(pixels, closeTo(pixels.roundToDouble(), 0.001), reason: '$edge in $window');
        }
      }
    });
  }
}
