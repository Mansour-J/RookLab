import 'dart:math';
import 'dart:typed_data';
import 'dart:ui';

import 'package:chessground/chessground.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The contrast ratio as defined by WCAG 2, from 1 to 21.
double contrast(Color a, Color b) {
  final luminances = [a.computeLuminance(), b.computeLuminance()];
  return (luminances.reduce(max) + 0.05) / (luminances.reduce(min) + 0.05);
}

/// Checks that every text and icon on the screen stands out from what is behind it.
///
/// Flutter's `textContrastGuideline` takes both colours from a picture of the screen. If the lines of
/// the letters are thin, their colour is hardly in there, and what it finds instead depends on the
/// platform. But we know the colour of the text, so only what is behind it has to come from the picture.
///
/// Leaves out what is disabled, as WCAG does, and the board, which has tests of its own.
Future<void> expectEnoughContrast(WidgetTester tester, {required String reason}) async {
  final picture = await _Picture.of(tester);
  final problems = <String>[];
  final board = find.byType(Chessboard);
  for (final finder in [find.byType(RichText), find.byType(EditableText)]) {
    for (final element in finder.hitTestable().evaluate()) {
      final self = find.byElementPredicate((other) => other == element);
      if (find.ancestor(of: self, matching: board).evaluate().isNotEmpty) continue;
      final semantics = tester.getSemantics(self).getSemanticsData();
      if (semantics.flagsCollection.isEnabled == Tristate.isFalse) continue;

      final box = element.renderObject! as RenderBox;
      // A filled icon can cover most of its own area, so a little around it counts too.
      final isIcon = find.ancestor(of: self, matching: find.byType(Icon)).evaluate().isNotEmpty;
      var area = box.localToGlobal(Offset.zero) & box.size;
      // What is scrolled half out of sight has something else in front of the other half.
      for (final list in find.ancestor(of: self, matching: find.byType(Viewport)).evaluate()) {
        final view = list.renderObject! as RenderBox;
        area = area.intersect(view.localToGlobal(Offset.zero) & view.size);
      }
      if (area.width < 1 || area.height < 1) continue;
      final behind = picture.mainColor(isIcon ? area.inflate(3) : area);
      for (final (text, style) in switch (element.widget) {
        RichText(:final text) => _parts(text),
        EditableText(:final controller, :final style) => [(controller.text, style)],
        _ => const <(String, TextStyle)>[],
      }) {
        if (text.trim().isEmpty) continue;
        final color = Color.alphaBlend(style.color!, behind);
        // WCAG asks for less if the lines are thick. The characters of icons are those for private use.
        final isLarge =
            (style.fontSize ?? kDefaultFontSize) >= 24 ||
            text.runes.every((character) => character >= 0xE000);
        final ratio = contrast(color, behind);
        if (ratio < (isLarge ? 3 : 4.5)) {
          problems.add('${ratio.toStringAsFixed(2)} for "$text", $color on $behind');
        }
      }
    }
  }
  expect(problems, isEmpty, reason: 'contrast, $reason');
}

/// The colours that can be seen in an [area] of the screen.
Future<Set<Color>> colorsIn(WidgetTester tester, Rect area) async =>
    (await _Picture.of(tester)).colorsIn(area).keys.toSet();

/// The pieces of a text with their own style, and that style.
Iterable<(String, TextStyle)> _parts(
  InlineSpan span, [
  TextStyle inherited = const TextStyle(),
]) sync* {
  if (span is! TextSpan) return;
  final style = inherited.merge(span.style);
  if (span.text case final text?) yield (text, style);
  for (final child in span.children ?? const <InlineSpan>[]) {
    yield* _parts(child, style);
  }
}

class _Picture {
  _Picture(this._pixels, this._width, this._height);

  static Future<_Picture> of(WidgetTester tester) async {
    final view = tester.binding.renderViews.single;
    final layer = view.debugLayer! as OffsetLayer;
    final picture = await tester.runAsync(() async {
      final image = await layer.toImage(
        view.paintBounds,
        pixelRatio: 1 / view.flutterView.devicePixelRatio,
      );
      final pixels = (await image.toByteData())!;
      final picture = _Picture(pixels, image.width, image.height);
      image.dispose();
      return picture;
    });
    return picture!;
  }

  final ByteData _pixels;
  final int _width;
  final int _height;

  /// The colour of most of the pixels in [area]. A text covers less than half of its own.
  Color mainColor(Rect area) =>
      colorsIn(area).entries.reduce((a, b) => a.value >= b.value ? a : b).key;

  /// The colours in [area], and how many pixels have them.
  Map<Color, int> colorsIn(Rect area) {
    final counts = <int, int>{};
    final visible = area.intersect(Offset.zero & Size(_width.toDouble(), _height.toDouble()));
    for (var y = visible.top.floor(); y < visible.bottom.floor(); y++) {
      for (var x = visible.left.floor(); x < visible.right.floor(); x++) {
        counts.update(_pixels.getUint32((y * _width + x) * 4), (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return {
      for (final MapEntry(key: rgba, value: count) in counts.entries)
        Color((rgba & 0xFF) << 24 | rgba >> 8): count,
    };
  }
}
