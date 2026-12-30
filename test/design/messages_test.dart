import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/openings/openings_screen.dart';
import 'package:rooklab/training/openings.dart';

import '../support/app.dart';

void main() {
  /// Where the message is that the app shows when the user wants to learn an opening.
  Future<Rect> messageIn(WidgetTester tester, Size window) async {
    await tester.startApp(screen: window);
    await tester.openAt('/training/openings');
    tester.container().read(explorerProvider.notifier).open(Opening.gameOf('e4 e5 Nf3'));
    await tester.pumpAndSettle();
    await tester.chooseFromMenu('Learn it as White');
    final text = find.text('Added to the openings that you are learning');
    return tester.getRect(find.ancestor(of: text, matching: find.byType(Material)).first);
  }

  testWidgets('a message has the width of a phone', (tester) async {
    final message = await messageIn(tester, Screens.phone);
    expect(message.width, greaterThan(Screens.phone.width - 40));
  });

  for (final window in [Screens.desktop, Screens.tabletSideways]) {
    testWidgets('a message in a window of $window is not in front of the buttons', (tester) async {
      final message = await messageIn(tester, window);
      expect(message.width, 360);
      for (final button in ['To the start', 'Previous move', 'Next move', 'Flip board', 'More']) {
        final place = tester.getRect(find.byTooltip(button));
        expect(place.overlaps(message), isFalse, reason: button);
      }
    });
  }
}
