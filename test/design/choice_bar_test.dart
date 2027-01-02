import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/theme.dart';

void main() {
  Future<SegmentedButton<int>> show(
    WidgetTester tester, {
    required double width,
    double textSize = 1,
    ValueChanged<int>? onSelected,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textSize)),
          child: Center(
            child: SizedBox(
              width: width,
              child: ChoiceBar(
                choices: const [
                  (value: 1, label: 'System', icon: Icons.brightness_auto_outlined),
                  (value: 2, label: 'Light', icon: Icons.light_mode_outlined),
                  (value: 3, label: 'Dark', icon: Icons.dark_mode_outlined),
                ],
                selected: 2,
                onSelected: onSelected ?? (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    // No label is broken over two lines.
    for (final label in ['System', 'Light', 'Dark']) {
      final text = tester.renderObject<RenderParagraph>(find.text(label));
      expect(text.size.height, lessThan(30 * textSize), reason: '$label, $width, $textSize');
    }
    return tester.widget(find.byType(SegmentedButton<int>));
  }

  testWidgets('leaves out the icons first when it gets narrow, and then stacks up', (tester) async {
    for (final (width, textSize, direction, icons) in [
      (400.0, 1.0, Axis.horizontal, 3),
      (296.0, 1.0, Axis.horizontal, 0),
      (296.0, 2.0, Axis.vertical, 3),
      (150.0, 1.0, Axis.vertical, 3),
    ]) {
      final bar = await show(tester, width: width, textSize: textSize);
      expect(bar.direction, direction, reason: '$width, $textSize');
      expect(find.byType(Icon), findsNWidgets(icons), reason: '$width, $textSize');
    }
  });

  testWidgets('breaks long words of large text into lines, and cuts nothing off', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 216,
            child: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: ChoiceBar(
                choices: const [
                  (value: 1, label: 'White at the bottom', icon: null),
                  (value: 2, label: 'Black at the bottom', icon: Icons.dark_mode_outlined),
                ],
                selected: 1,
                onSelected: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    final bar = tester.getRect(find.byType(ChoiceBar<int>));
    for (final label in ['White at the bottom', 'Black at the bottom']) {
      final text = tester.getRect(find.text(label));
      expect(text.left, greaterThanOrEqualTo(bar.left));
      expect(text.right, lessThanOrEqualTo(bar.right));
      final lines = tester.renderObject<RenderParagraph>(find.text(label));
      expect(lines.size.height, lines.getMaxIntrinsicHeight(lines.size.width));
      expect(lines.size.height, greaterThan(60));
    }
  });

  testWidgets('reports what is chosen', (tester) async {
    final chosen = <int>[];
    final bar = await show(tester, width: 400, onSelected: chosen.add);
    expect(bar.selected, {2});
    await tester.tap(find.text('Dark'));
    expect(chosen, [3]);
  });
}
