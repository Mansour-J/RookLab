import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/documents/diagram.dart';
import 'package:rooklab/documents/text_document.dart';
import 'package:rooklab/features/books/pages_controller.dart';
import 'package:rooklab/features/books/text_block.dart';

/// A book whose text flows, from the top to the bottom. In place of the pages, the letters get larger.
class TextPages extends StatefulWidget {
  const TextPages({
    super.key,
    required this.document,
    required this.controller,
    required this.scale,
    required this.onResized,
    required this.buildDiagrams,
  });

  final TextDocument document;
  final PagesController controller;

  /// How large the text is.
  final double scale;

  /// Asks for larger letters, or for smaller ones.
  final void Function({required bool isLarger}) onResized;

  /// What is in front of a picture of this size. The first picture on a page is 0.
  final List<Widget> Function(int page, int picture, Size size) buildDiagrams;

  @override
  State<TextPages> createState() => _TextPagesState();
}

class _TextPagesState extends State<TextPages> implements MovingPages {
  final _scroll = ScrollController();
  final _pages = <int, GlobalKey>{};
  final _pictures = <(int, int), GlobalKey>{};
  static const _centre = ValueKey('centre');

  /// The page from which the list is laid out, in both directions. Nobody knows how high the pages are before they are
  /// on the screen. So to go far, the list starts again from there.
  late int _anchor = _pageOf(widget.controller.place);

  /// Where to go when everything has its new size: first to a place, and then to a diagram.
  late double? _place = widget.controller.place;
  Diagram? _diagram;
  bool _isGoing = false;

  double _width = 0;

  /// The fingers on the screen, and how far they were from each other when the letters got their size.
  final _fingers = <int, Offset>{};
  double _distance = 1;
  double _padScale = 1;

  /// How much two fingers, or the wheel, have to do for the next size.
  static const _step = 1.25;
  double _wheel = 0;

  /// A line with more letters is hard to read.
  static const _comfortable = 680.0;

  int _pageOf(double place) => place.floor().clamp(1, widget.document.length);

  @override
  void initState() {
    super.initState();
    widget.controller.attach(this);
    _scroll.addListener(_measureSoon);
    _goSoon();
  }

  @override
  void didUpdateWidget(TextPages old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      old.controller.detach(this);
      widget.controller.attach(this);
    }
    if (old.scale != widget.scale) _keepPlace();
  }

  @override
  void dispose() {
    widget.controller.detach(this);
    _scroll.dispose();
    super.dispose();
  }

  /// Stays at the same words when all pages get another height.
  void _keepPlace() {
    _place ??= widget.controller.place;
    _goSoon();
  }

  @override
  void goTo(double place) {
    _place = place;
    _goSoon();
  }

  @override
  void show(Diagram diagram) {
    _diagram = diagram;
    _goSoon();
  }

  void _goSoon() {
    if (_isGoing) return;
    _isGoing = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _isGoing = false;
        if (mounted) _go();
      })
      ..ensureVisualUpdate();
  }

  void _go() {
    if (_place case final place?) {
      final page = _pageOf(place);
      final box = _boxOf(_pages[page]);
      if (box == null) return _goFrom(page);
      _place = null;
      _jump(_offsetOf(box) + (place - page).clamp(0, 1) * box.size.height);
    }
    if (_diagram case final diagram?) {
      final page = _pageOf(diagram.place.page.toDouble());
      if (_boxOf(_pages[page]) == null) return _goFrom(page);
      _diagram = null;
      if (_boxOf(_pictures[(page, diagram.picture)]) case final box?) {
        const margin = 16.0;
        final start = _offsetOf(box) - margin;
        final end = start + box.size.height + 2 * margin - _scroll.position.viewportDimension;
        // If there is not enough room for all of it, its start is more important.
        _jump(math.min(start, math.max(_scroll.offset, end)));
      }
    }
    _measureSoon();
  }

  /// Lays out the list from another [page], and goes on then.
  void _goFrom(int page) {
    setState(() => _anchor = page);
    _scroll.jumpTo(0);
    _goSoon();
  }

  static RenderBox? _boxOf(GlobalKey? key) => key?.currentContext?.findRenderObject() as RenderBox?;

  static double _offsetOf(RenderBox box) =>
      RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset;

  void _jump(double offset) {
    final position = _scroll.position;
    position.jumpTo(offset.clamp(position.minScrollExtent, position.maxScrollExtent));
  }

  bool _isMeasuring = false;

  /// When the pages are where they belong now.
  void _measureSoon() {
    if (_isMeasuring) return;
    _isMeasuring = true;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        _isMeasuring = false;
        if (mounted && _place == null) _measure();
      })
      ..ensureVisualUpdate();
  }

  void _measure() {
    final window = context.findRenderObject()! as RenderBox;
    int? first;
    int? last;
    var place = widget.controller.place;
    for (final page in _pages.keys.toList()..sort()) {
      final box = _boxOf(_pages[page]);
      if (box == null) {
        _pages.remove(page);
        continue;
      }
      final top = box.localToGlobal(Offset.zero, ancestor: window).dy;
      final isInSight = top + box.size.height > 1 && top < window.size.height;
      if (!isInSight) continue;
      if (first == null) {
        first = page;
        place = page + (-top / box.size.height).clamp(0, 0.999);
      }
      last = page;
    }
    if (first != null && last != null) widget.controller.onMoved(place, first: first, last: last);
  }

  @override
  void scrollBy(double windows) {
    final position = _scroll.position;
    final target = (position.pixels + windows * position.viewportDimension).clamp(
      position.minScrollExtent,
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
  void zoomBy(double factor) => widget.onResized(isLarger: factor > 1);

  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    if (!HardwareKeyboard.instance.isControlPressed && !HardwareKeyboard.instance.isMetaPressed) {
      return;
    }
    // Otherwise the pages would scroll at the same time.
    GestureBinding.instance.pointerSignalResolver.register(event, (_) {
      _wheel -= event.scrollDelta.dy;
      if (_wheel.abs() < 50) return;
      zoomBy(_wheel > 0 ? 2 : 0.5);
      _wheel = 0;
    });
  }

  void _onFingerMoved(PointerMoveEvent event) {
    if (!_fingers.containsKey(event.pointer)) return;
    _fingers[event.pointer] = event.localPosition;
    if (_fingers.length != 2) return;
    final distance = _measureFingers();
    final ratio = distance / _distance;
    if (ratio < _step && ratio > 1 / _step) return;
    _distance = distance;
    zoomBy(ratio);
  }

  double _measureFingers() {
    final [a, b] = _fingers.values.toList();
    return math.max(1, (a - b).distance);
  }

  void _onFinger(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch) return;
    _fingers[event.pointer] = event.localPosition;
    if (_fingers.length == 2) _distance = _measureFingers();
  }

  Widget _pageAt(int page) {
    var picture = 0;
    return Padding(
      key: _pages[page] ??= GlobalKey(),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: _comfortable * math.max(1, widget.scale)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              for (final block in widget.document.blocksOf(page))
                if (block is PictureBlock || block is BoardBlock)
                  _blockAt(page, block, picture: picture++)
                else
                  _blockAt(page, block),
            ],
          ),
        ),
      ),
    );
  }

  Widget _blockAt(int page, Block block, {int? picture}) => TextBlock(
    key: picture == null ? null : _pictures[(page, picture)] ??= GlobalKey(),
    block,
    document: widget.document,
    scale: widget.scale,
    onOpen: (page) => goTo(page.toDouble()),
    buildDiagrams: (size) => widget.buildDiagrams(page, picture!, size),
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth != _width) {
        if (_width > 0) _keepPlace();
        _width = constraints.maxWidth;
      }
      return Listener(
        onPointerSignal: _onSignal,
        onPointerDown: _onFinger,
        onPointerMove: _onFingerMoved,
        onPointerUp: (event) => _fingers.remove(event.pointer),
        onPointerCancel: (event) => _fingers.remove(event.pointer),
        onPointerPanZoomStart: (_) => _padScale = 1,
        onPointerPanZoomUpdate: (event) {
          final ratio = event.scale / _padScale;
          if (ratio < _step && ratio > 1 / _step) return;
          _padScale = event.scale;
          zoomBy(ratio);
        },
        child: SelectionArea(
          child: CustomScrollView(
            controller: _scroll,
            center: _centre,
            slivers: [
              SliverList.builder(
                itemCount: _anchor - 1,
                itemBuilder: (context, index) => _pageAt(_anchor - 1 - index),
              ),
              SliverList.builder(
                key: _centre,
                itemCount: widget.document.length - _anchor + 1,
                itemBuilder: (context, index) => _pageAt(_anchor + index),
              ),
            ],
          ),
        ),
      );
    },
  );
}
