import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Where the pages of a book are, if each of them is 1 wide. The last entry is where the book ends.
class PageColumn {
  PageColumn(Iterable<Size> sizes) {
    var top = 0.0;
    for (final size in sizes) {
      _tops.add(top);
      _heights.add(size.height / size.width);
      top += _heights.last + gap;
    }
    height = math.max(0, top - gap);
  }

  /// Between two pages.
  static const gap = 0.02;

  final _tops = <double>[];
  final _heights = <double>[];
  late final double height;

  int get length => _tops.length;

  double topOf(int page) => _tops[page - 1];
  double heightOf(int page) => _heights[page - 1];

  /// The page at this distance from the start, or the one before it if that is between two pages.
  int pageAt(double distance) {
    var low = 0;
    var high = length - 1;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (_tops[middle] <= distance) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return low + 1;
  }

  /// See `PagesController`.
  double placeAt(double distance) {
    final page = pageAt(distance);
    return page + ((distance - topOf(page)) / heightOf(page)).clamp(0, 0.999);
  }

  double distanceOf(double place) {
    final page = place.floor().clamp(1, length);
    return topOf(page) + heightOf(page) * (place - page).clamp(0, 1);
  }
}

/// Shows the pages below each other. They can be wider than the window.
class PagesView extends TwoDimensionalScrollView {
  const PagesView({
    super.key,
    required super.delegate,
    required super.verticalDetails,
    required super.horizontalDetails,
    required this.column,
    required this.pageWidth,
    required this.focus,
    required this.around,
  }) : super(
         diagonalDragBehavior: DiagonalDragBehavior.free,
         scrollCacheExtent: const ScrollCacheExtent.viewport(1),
       );

  final PageColumn column;
  final double pageWidth;

  /// What stays where it is in the window when the pages get another size.
  final Offset focus;

  /// Goes around the pages, inside what scrolls. It hears of the wheel of the mouse first.
  final Widget Function(Widget pages) around;

  @override
  Widget buildViewport(
    BuildContext context,
    ViewportOffset verticalOffset,
    ViewportOffset horizontalOffset,
  ) => around(
    _PagesViewport(
      delegate: delegate,
      verticalOffset: verticalOffset,
      horizontalOffset: horizontalOffset,
      scrollCacheExtent: scrollCacheExtent,
      column: column,
      pageWidth: pageWidth,
      focus: focus,
    ),
  );
}

class _PagesViewport extends TwoDimensionalViewport {
  const _PagesViewport({
    required super.delegate,
    required super.verticalOffset,
    required super.horizontalOffset,
    required super.scrollCacheExtent,
    required this.column,
    required this.pageWidth,
    required this.focus,
  }) : super(
         verticalAxisDirection: AxisDirection.down,
         horizontalAxisDirection: AxisDirection.right,
         mainAxis: Axis.vertical,
       );

  final PageColumn column;
  final double pageWidth;
  final Offset focus;

  @override
  RenderPages createRenderObject(BuildContext context) => RenderPages(
    horizontalOffset: horizontalOffset,
    verticalOffset: verticalOffset,
    delegate: delegate,
    childManager: context as TwoDimensionalChildManager,
    scrollCacheExtent: scrollCacheExtent,
    column: column,
    pageWidth: pageWidth,
    focus: focus,
  );

  @override
  void updateRenderObject(BuildContext context, RenderPages renderObject) => renderObject
    ..horizontalOffset = horizontalOffset
    ..verticalOffset = verticalOffset
    ..delegate = delegate
    ..scrollCacheExtent = scrollCacheExtent ?? renderObject.scrollCacheExtent
    ..focus = focus
    ..pageWidth = pageWidth
    ..column = column;
}

class RenderPages extends RenderTwoDimensionalViewport {
  RenderPages({
    required super.horizontalOffset,
    required super.verticalOffset,
    required super.delegate,
    required super.childManager,
    required super.scrollCacheExtent,
    required this._column,
    required this._pageWidth,
    required this.focus,
  }) : super(
         horizontalAxisDirection: AxisDirection.right,
         verticalAxisDirection: AxisDirection.down,
         mainAxis: Axis.vertical,
       );

  Offset focus;

  PageColumn _column;
  set column(PageColumn value) {
    if (identical(value, _column)) return;
    _column = value;
    markNeedsLayout();
  }

  double _pageWidth;
  set pageWidth(double value) {
    if (value == _pageWidth) return;
    _pageWidth = value;
    markNeedsLayout();
  }

  /// The width and the left edge of the pages when they were laid out the last time.
  ({double width, double left})? _last;

  @override
  void layoutChildSequence() {
    final Size(width: windowWidth, height: windowHeight) = viewportDimension;
    final left = math.max(0.0, (windowWidth - _pageWidth) / 2);
    if (_last case (:final width, left: final lastLeft) when width != _pageWidth) {
      final ratio = _pageWidth / width;
      final Offset(:dx, :dy) = focus;
      final top = (verticalOffset.pixels + dy) * ratio - dy;
      final start = (horizontalOffset.pixels + dx - lastLeft) * ratio + left - dx;
      verticalOffset.correctBy(top - verticalOffset.pixels);
      horizontalOffset.correctBy(start - horizontalOffset.pixels);
    }
    _last = (width: _pageWidth, left: left);
    verticalOffset.applyContentDimensions(
      0,
      math.max(0, _column.height * _pageWidth - windowHeight),
    );
    horizontalOffset.applyContentDimensions(0, math.max(0, _pageWidth - windowWidth));

    final cache = scrollCacheExtent.value * windowHeight;
    final top = verticalOffset.pixels;
    final first = _column.pageAt((top - cache) / _pageWidth);
    final last = _column.pageAt((top + windowHeight + cache) / _pageWidth);
    for (var page = first; page <= last; page++) {
      final child = buildOrObtainChildFor(ChildVicinity(xIndex: 0, yIndex: page - 1));
      if (child == null) continue;
      child.layout(BoxConstraints.tight(Size(1, _column.heightOf(page)) * _pageWidth));
      parentDataOf(child).layoutOffset = Offset(
        left - horizontalOffset.pixels,
        _column.topOf(page) * _pageWidth - top,
      );
    }
  }
}
