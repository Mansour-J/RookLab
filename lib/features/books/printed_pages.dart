import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/documents/diagram.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/features/books/pages_controller.dart';
import 'package:rooklab/features/books/pages_viewport.dart';

/// The pages of a book as they were printed, below each other. They can be moved and made larger in all ways that people
/// know from maps.
class PrintedPages extends StatefulWidget {
  const PrintedPages({
    super.key,
    required this.document,
    required this.controller,
    required this.zoom,
    required this.onZoomChosen,
    required this.buildPage,
    required this.buildDiagrams,
  });

  final PrintedDocument document;
  final PagesController controller;

  /// How large the pages are at the start. See `documentZoomProvider`.
  final double zoom;

  /// Called when the user has made the pages larger or smaller with more than their fingers, which is for longer.
  final ValueChanged<double> onZoomChosen;

  /// Draws a page. The `partInSight` is for a `PrintedPage`.
  final Widget Function(int page, Rect? Function(int page) partInSight) buildPage;

  /// What is in front of a page of this size.
  final List<Widget> Function(int page, Size size) buildDiagrams;

  @override
  State<PrintedPages> createState() => _PrintedPagesState();
}

class _PrintedPagesState extends State<PrintedPages> implements MovingPages {
  late PageColumn _column = _measure();
  ScrollController? _down;
  final _across = ScrollController();

  /// 1 if the pages are as wide as the window, or as is comfortable in a large one.
  late double _zoom = widget.zoom.clamp(_minZoom, _maxZoom);
  Offset _focus = Offset.zero;
  Size _window = Size.zero;

  /// The fingers on the screen, and where they are.
  final _fingers = <int, Offset>{};

  /// How much a touchpad has made it larger since two fingers were put on it.
  double _padScale = 1;

  static const _comfortable = 840.0;
  static const _minZoom = 0.4;
  static const _maxZoom = 8.0;

  /// How much a double tap makes it larger.
  static const _closer = 2.2;

  double get _pageWidth => math.min(_window.width, _comfortable) * _zoom;

  PageColumn _measure() => PageColumn([
    for (var page = 1; page <= widget.document.length; page++) widget.document.sizeOf(page),
  ]);

  @override
  void initState() {
    super.initState();
    widget.controller.attach(this);
  }

  @override
  void didUpdateWidget(PrintedPages old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.detach(this);
      widget.controller.attach(this);
    }
    if (old.document != widget.document) _column = _measure();
  }

  @override
  void dispose() {
    widget.controller.detach(this);
    _down?.dispose();
    _across.dispose();
    super.dispose();
  }

  void _onScroll() {
    final down = _down!;
    if (!down.hasClients) return;
    final top = down.offset / _pageWidth;
    widget.controller.onMoved(
      _column.placeAt(top),
      first: _column.pageAt(top),
      last: _column.pageAt(top + _window.height / _pageWidth),
    );
  }

  @override
  void goTo(double place) => _down!.jumpTo(
    (_column.distanceOf(place) * _pageWidth).clamp(0, _down!.position.maxScrollExtent),
  );

  @override
  void show(Diagram diagram) {
    final Diagram(:area, place: (document: _, :page, number: _)) = diagram;
    final height = _column.heightOf(page);
    final left = math.max(0, (_window.width - _pageWidth) / 2);
    _bringIntoSight(
      _down!,
      (_column.topOf(page) + area.top * height) * _pageWidth,
      (_column.topOf(page) + area.bottom * height) * _pageWidth,
      _window.height,
    );
    _bringIntoSight(
      _across,
      left + area.left * _pageWidth,
      left + area.right * _pageWidth,
      _window.width,
    );
  }

  /// If there is not enough room for all of it, its start is more important.
  static void _bringIntoSight(ScrollController scroll, double start, double end, double window) {
    const margin = 16.0;
    final target = math.min(start - margin, math.max(scroll.offset, end + margin - window));
    scroll.jumpTo(target.clamp(0, scroll.position.maxScrollExtent));
  }

  @override
  void scrollBy(double windows) {
    final position = _down!.position;
    final target = (position.pixels + windows * _window.height).clamp(
      0.0,
      position.maxScrollExtent,
    );
    final duration = Motion.of(context, Motion.quick);
    if (duration == Duration.zero) {
      position.jumpTo(target);
    } else {
      unawaited(position.animateTo(target, duration: duration, curve: Curves.easeOut));
    }
  }

  @override
  void zoomBy(double factor) => _choose(_zoom * factor, _window.center(Offset.zero));

  void _choose(double zoom, Offset focus) {
    _zoomTo(zoom, focus);
    widget.onZoomChosen(_zoom);
  }

  void _zoomTo(double zoom, Offset focus) {
    final next = zoom.clamp(_minZoom, _maxZoom);
    if (next == _zoom) return;
    _rest();
    setState(() {
      _zoom = next;
      _focus = focus;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _onScroll();
    });
  }

  /// Ends whatever moves the pages now.
  void _rest() {
    for (final controller in [_down!, _across]) {
      if (controller.hasClients) controller.jumpTo(controller.offset);
    }
  }

  void _onSignal(PointerSignalEvent event) {
    if (event is PointerScaleEvent) {
      _zoomTo(_zoom * event.scale, event.localPosition);
    } else if (event is PointerScrollEvent &&
        (HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed)) {
      // Otherwise the pages would scroll at the same time.
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        _choose(_zoom * math.exp(-event.scrollDelta.dy / 500), event.localPosition);
      });
    }
  }

  void _onFingerMoved(PointerMoveEvent event) {
    if (!_fingers.containsKey(event.pointer)) return;
    if (_fingers.length < 2) {
      _fingers[event.pointer] = event.localPosition;
      return;
    }
    (Offset middle, double distance) measure() {
      final [a, b, ...] = _fingers.values.toList();
      return ((a + b) / 2, (a - b).distance);
    }

    final (before, distanceBefore) = measure();
    _fingers[event.pointer] = event.localPosition;
    final (after, distance) = measure();
    _rest();
    final moved = after - before;
    final down = _down!.position;
    final across = _across.position;
    down.jumpTo((down.pixels - moved.dy).clamp(0, down.maxScrollExtent));
    across.jumpTo((across.pixels - moved.dx).clamp(0, across.maxScrollExtent));
    if (distanceBefore > 0) _zoomTo(_zoom * distance / distanceBefore, after);
  }

  void _onDoubleTap(Offset position) {
    final pages = context.findRenderObject()! as RenderBox;
    _zoomTo(_zoom > 1.1 ? 1 : _closer, pages.globalToLocal(position));
  }

  Rect? _partInSight(int page) {
    final down = _down!;
    if (!down.hasClients || !_across.hasClients) return null;
    final left = math.max(0, (_window.width - _pageWidth) / 2);
    final size = Size(1, _column.heightOf(page)) * _pageWidth;
    final top = _column.topOf(page) * _pageWidth;
    final inSight = Rect.fromLTWH(
      _across.offset - left,
      down.offset - top,
      _window.width,
      _window.height,
    ).intersect(Offset.zero & size);
    if (inSight.width <= 0 || inSight.height <= 0) return null;
    return Rect.fromLTRB(
      inSight.left / size.width,
      inSight.top / size.height,
      inSight.right / size.width,
      inSight.bottom / size.height,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final hasWindow = _window != Size.zero;
      if (_window.width != constraints.maxWidth) _focus = Offset(constraints.maxWidth / 2, 0);
      if (_window != constraints.biggest) {
        _window = constraints.biggest;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _onScroll();
        });
      }
      if (!hasWindow) {
        _down = ScrollController(
          initialScrollOffset: _column.distanceOf(widget.controller.place) * _pageWidth,
        )..addListener(_onScroll);
      }
      final pages = PagesView(
        verticalDetails: ScrollableDetails.vertical(controller: _down),
        horizontalDetails: ScrollableDetails.horizontal(controller: _across),
        delegate: TwoDimensionalChildBuilderDelegate(
          maxXIndex: 0,
          maxYIndex: _column.length - 1,
          // They have one themselves.
          addRepaintBoundaries: false,
          builder: (context, vicinity) {
            final page = vicinity.yIndex + 1;
            return Stack(
              key: ValueKey(page),
              fit: StackFit.expand,
              children: [
                // Behind the diagrams, because a tap on one would wait for the second tap otherwise.
                GestureDetector(
                  excludeFromSemantics: true,
                  onDoubleTapDown: context.hasMouse
                      ? null
                      : (tap) => _onDoubleTap(tap.globalPosition),
                  // Without this, the one above is never called.
                  onDoubleTap: context.hasMouse ? null : () {},
                  child: widget.buildPage(page, _partInSight),
                ),
                ...widget.buildDiagrams(page, Size(1, _column.heightOf(page)) * _pageWidth),
              ],
            );
          },
        ),
        column: _column,
        pageWidth: _pageWidth,
        focus: _focus,
        around: (pages) => Listener(
          onPointerSignal: _onSignal,
          onPointerDown: (event) {
            if (event.kind == PointerDeviceKind.touch) {
              _fingers[event.pointer] = event.localPosition;
            }
          },
          onPointerMove: _onFingerMoved,
          onPointerUp: (event) => _fingers.remove(event.pointer),
          onPointerCancel: (event) => _fingers.remove(event.pointer),
          onPointerPanZoomStart: (_) => _padScale = 1,
          onPointerPanZoomUpdate: (event) {
            if (event.scale == _padScale) return;
            _zoomTo(_zoom * event.scale / _padScale, event.localPosition);
            _padScale = event.scale;
          },
          child: pages,
        ),
      );
      // There is nothing on a page that could be selected, so a mouse can move it as a hand does.
      return ScrollConfiguration(
        behavior: ScrollConfiguration.of(context)
            .copyWith(dragDevices: PointerDeviceKind.values.toSet()),
        child: pages,
      );
    },
  );
}
