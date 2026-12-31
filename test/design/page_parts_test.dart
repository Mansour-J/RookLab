import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/wheel_steps.dart';
import 'package:rooklab/design/hold_button.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/design/two_columns.dart';

void main() {
  group('a button that can be held down', () {
    /// How many steps there were. There are ten at most.
    late int steps;
    late StateSetter change;

    Future<void> show(WidgetTester tester) async {
      steps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                change = setState;
                return HoldButton(
                  icon: Icons.chevron_right,
                  label: 'Next move',
                  onPressed: steps == 10 ? null : () => setState(() => steps++),
                );
              },
            ),
          ),
        ),
      );
    }

    testWidgets('does one step when it is tapped', (tester) async {
      await show(tester);
      await tester.tap(find.byType(HoldButton));
      await tester.pump(const Duration(seconds: 2));
      expect(steps, 1);
    });

    testWidgets('goes on while it is held down, and stops with the finger', (tester) async {
      await show(tester);
      final finger = await tester.startGesture(tester.getCenter(find.byType(HoldButton)));
      await tester.pump(const Duration(milliseconds: 400));
      expect(steps, 0);
      await tester.pump(const Duration(milliseconds: 100));
      expect(steps, 1);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(milliseconds: 110));
      }
      expect(steps, 4);
      await finger.up();
      await tester.pump(const Duration(seconds: 1));
      expect(steps, 4, reason: 'letting go is not another step');
      await tester.tap(find.byType(HoldButton));
      await tester.pump();
      expect(steps, 5);
    });

    testWidgets('stops at the end, and when the finger moves away', (tester) async {
      await show(tester);
      var finger = await tester.startGesture(tester.getCenter(find.byType(HoldButton)));
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 110));
      }
      expect(steps, 10);
      await finger.up();
      expect(tester.widget<IconButton>(find.byType(IconButton)).onPressed, isNull);
      // Back from the end, a key works at once. No finger comes down before that.
      change(() => steps = 5);
      await tester.pump();
      Focus.of(tester.element(find.byIcon(Icons.chevron_right))).requestFocus();
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(steps, 6);

      await show(tester);
      finger = await tester.startGesture(tester.getCenter(find.byType(HoldButton)));
      await finger.moveBy(const Offset(0, 100));
      await tester.pump(const Duration(seconds: 1));
      expect(steps, 0);
      await finger.up();
    });

    testWidgets('is one thing with a name for screen readers', (tester) async {
      final semantics = tester.ensureSemantics();
      await show(tester);
      expect(
        tester.getSemantics(find.byType(IconButton)),
        isSemantics(tooltip: 'Next move', isButton: true, hasTapAction: true),
      );
      semantics.dispose();
    });
  });

  group('columns', () {
    Future<void> show(WidgetTester tester, double width, Widget child, {double text = 1}) =>
        tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(text)),
              child: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(width: width, child: child),
              ),
            ),
          ),
        );

    testWidgets('are there if each has the width that it needs', (tester) async {
      const columns = TwoColumns(left: [Text('a'), Text('b')], right: [Text('c')]);
      double x(String text) => tester.getTopLeft(find.text(text)).dx;
      await show(tester, 800, columns);
      expect(x('c'), greaterThan(x('b')));
      expect(tester.getTopLeft(find.text('c')).dy, tester.getTopLeft(find.text('a')).dy);
      await show(tester, 790, columns);
      expect({x('a'), x('b'), x('c')}, {0});
      // Large text needs more.
      await show(tester, 800, columns, text: 2);
      expect(x('c'), 0);
      // Nothing beside it is no column.
      await show(tester, 800, const TwoColumns(left: [Text('a')], right: []));
      expect(tester.getSize(find.byType(TwoColumns)).width, 800);
    });

    testWidgets('are filled row by row', (tester) async {
      final all = InColumns(
        minWidth: 200,
        children: [for (var i = 0; i < 5; i++) SizedBox(height: 10, child: Text('$i'))],
      );
      List<Offset> places() => [
        for (var i = 0; i < 5; i++) tester.getTopLeft(find.byType(SizedBox).at(i + 1)),
      ];
      await show(tester, 1000, all);
      // Three at most.
      expect(places().map((it) => it.dy), [0, 0, 0, 10, 10]);
      await show(tester, 450, all);
      expect(places().map((it) => it.dy), [0, 0, 10, 10, 20]);
      await show(tester, 300, all);
      expect(places().map((it) => it.dy), [0, 10, 20, 30, 40]);
    });

    testWidgets('a page keeps its title and its buttons in line with the rest', (tester) async {
      tester.view
        ..physicalSize = const Size(1600, 900)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          home: PageFrame(
            width: PageWidth.text,
            leading: IconButton(onPressed: () {}, icon: const Icon(Icons.arrow_back)),
            title: const Text('Title'),
            actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.more_vert))],
            body: const SizedBox.expand(key: ValueKey('body')),
            bottom: const SizedBox(key: ValueKey('bottom'), height: 50),
          ),
        ),
      );
      final body = tester.getRect(find.byKey(const ValueKey('body')));
      expect((body.left, body.right), (440, 1160));
      expect(tester.getRect(find.byKey(const ValueKey('bottom'))).width, 720);
      expect(tester.getRect(find.byIcon(Icons.arrow_back)).left, inInclusiveRange(440, 460));
      expect(tester.getRect(find.byIcon(Icons.more_vert)).right, inInclusiveRange(1140, 1160));
      expect(tester.getRect(find.text('Title')).left, inInclusiveRange(490, 510));
    });
  });

  testWidgets('a long title gets smaller before it is cut off', (tester) async {
    tester.view
      ..physicalSize = const Size(360, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    Future<({double height, bool isCut})> show(String title) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: PageFrame(
            leading: IconButton(onPressed: () {}, icon: const Icon(Icons.arrow_back)),
            title: Text(title),
            body: const SizedBox(),
          ),
        ),
      );
      final text = find.text(title);
      expect(tester.getRect(text).right, lessThanOrEqualTo(360));
      expect(tester.getRect(text).top, greaterThanOrEqualTo(0));
      expect(tester.getRect(text).bottom, lessThanOrEqualTo(56));
      return (
        height: tester.getRect(text).height,
        isCut: tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
      );
    }

    final (height: line, isCut: _) = await show('Games');
    final long = await show('A title that does not quite fit it');
    expect(long.isCut, isFalse);
    expect(long.height, inExclusiveRange(line * 0.7, line));
    final longer = await show('A title that would not even fit if it were as small as a heading');
    expect(longer.isCut, isFalse);
    expect(longer.height, greaterThan(line));
    expect((await show('A title without an end, ' * 9)).isCut, isTrue);
  });

  group('the keys of a page', () {
    late List<String> pressed;

    Future<void> show(WidgetTester tester) async {
      pressed = [];
      await tester.pumpWidget(
        MaterialApp(
          home: PageKeys(
            keys: [
              PageKey(
                const [SingleActivator(LogicalKeyboardKey.keyL)],
                'Leave',
                () => pressed.add('leave'),
              ),
              PageKey(
                const [SingleActivator(LogicalKeyboardKey.enter)],
                'Go on',
                () => pressed.add('go on'),
              ),
              const PageKey([SingleActivator(LogicalKeyboardKey.end)], 'End', null),
            ],
            onShowKeys: () => pressed.add('keys'),
            child: Scaffold(
              body: Column(
                children: [
                  const TextField(),
                  TextButton(onPressed: () => pressed.add('button'), child: const Text('Button')),
                ],
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('work, and are only text where somebody writes', (tester) async {
      await show(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyEvent(LogicalKeyboardKey.end);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(pressed, ['leave', 'go on']);
      await tester.tap(find.byType(TextField));
      await tester.pump();
      await tester.sendKeyEvent(LogicalKeyboardKey.keyL);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '?');
      expect(pressed, ['leave', 'go on']);
      // This is no letter.
      await tester.sendKeyEvent(LogicalKeyboardKey.f1);
      expect(pressed, ['leave', 'go on', 'keys']);
    });

    testWidgets('are listed wherever the question mark is on the keyboard', (tester) async {
      await show(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.slash, character: '/');
      expect(pressed, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.minus, character: '?');
      expect(pressed, ['keys']);
    });

    testWidgets('leave Enter to the button that somebody went to', (tester) async {
      await show(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(pressed, ['button']);
    });
  });

  testWidgets('the wheel goes one step at a time, both ways', (tester) async {
    final steps = <int>[];
    Widget page(ValueChanged<int>? onStep) => MaterialApp(
      home: ListView(
        children: [
          WheelSteps(
            onStep: onStep,
            child: const SizedBox(height: 300, child: ColoredBox(color: Colors.black)),
          ),
          const SizedBox(height: 3000),
        ],
      ),
    );
    await tester.pumpWidget(page(steps.add));
    final mouse = TestPointer(1, PointerDeviceKind.mouse)..hover(const Offset(100, 100));
    Future<void> turn(double by) => tester.sendEventToBinding(mouse.scroll(Offset(0, by)));
    await turn(100);
    await turn(-100);
    expect(steps, [1, -1]);
    // A touchpad moves by little at a time.
    for (var i = 0; i < 9; i++) {
      await turn(10);
    }
    expect(steps, [1, -1, 1, 1]);
    // Turning back begins again.
    await turn(-30);
    expect(steps, hasLength(4));
    await turn(-10);
    expect(steps.last, -1);
    ScrollPosition position() => tester.state<ScrollableState>(find.byType(Scrollable)).position;
    expect(position().pixels, 0);

    await tester.pumpWidget(page(null));
    await turn(100);
    await tester.pumpAndSettle();
    expect(steps, hasLength(5));
    expect(position().pixels, greaterThan(0));
  });
}
