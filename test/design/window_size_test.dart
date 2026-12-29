import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/design/window_size.dart';

import '../support/app.dart';

void main() {
  testWidgets('is the same with and without a context', (tester) async {
    addTearDown(tester.view.reset);
    final sizes = <WindowSize>[];
    for (final screen in [Screens.phone, Screens.tablet, Screens.desktop]) {
      tester.resizeTo(screen);
      await tester.pumpWidget(
        Builder(
          builder: (context) {
            sizes.add(WindowSize.of(context));
            return const SizedBox();
          },
        ),
      );
      expect(WindowSize.current, sizes.last);
    }
    expect(sizes.toSet(), hasLength(greaterThan(1)));
  });
}
