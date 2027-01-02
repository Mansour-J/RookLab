import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// A page as it was printed. It is drawn as sharp as the screen can show it: first as a whole, and when that gets too
/// large, the part that is in sight.
class PrintedPage extends StatefulWidget {
  const PrintedPage({
    super.key,
    required this.document,
    required this.page,
    required this.sight,
    required this.partInSight,
    required this.isDark,
    required this.diagrams,
  });

  final PrintedDocument document;
  final int page;

  /// Tells when something else came into sight.
  final Listenable sight;

  /// The part of the page that the window shows, from 0 to 1 in both directions. Null if none of it does.
  final Rect? Function(int page) partInSight;

  final bool isDark;

  /// The areas of the boards, from 0 to 1. On a dark page they stay as they are: otherwise White would have the black
  /// pieces.
  final List<Rect> diagrams;

  /// Where a page is paper before it is drawn, and what is beside the text then.
  static const darkPaper = Color(0xFF1E1E1E);

  @override
  State<PrintedPage> createState() => _PrintedPageState();
}

/// What was drawn. The [part] is from 0 to 1, and [scale] says how many pixels the whole page would have across.
typedef _Drawing = ({ui.Image image, Rect part, int scale});

class _PrintedPageState extends State<PrintedPage> {
  _Drawing? _whole;
  _Drawing? _detail;

  /// For screen readers.
  String? _text;

  double _pixels = 0;
  Timer? _soon;
  int _wanted = 0;

  /// A page with more pixels than this takes too long, and too much memory.
  static const _maxWhole = 5 * 1000 * 1000;

  /// The user may still be moving the page or its edge.
  static const _rest = Duration(milliseconds: 120);

  Size get _size => widget.document.sizeOf(widget.page);

  @override
  void initState() {
    super.initState();
    widget.sight.addListener(_onMoved);
  }

  @override
  void didUpdateWidget(PrintedPage old) {
    super.didUpdateWidget(old);
    if (old.sight != widget.sight) {
      old.sight.removeListener(_onMoved);
      widget.sight.addListener(_onMoved);
    }
    if (old.document != widget.document) unawaited(_draw());
  }

  @override
  void dispose() {
    widget.sight.removeListener(_onMoved);
    _soon?.cancel();
    _whole?.image.dispose();
    _detail?.image.dispose();
    super.dispose();
  }

  void _onSize(double pixels) {
    if (pixels == _pixels) return;
    _pixels = pixels;
    if (_whole == null) {
      unawaited(_draw());
    } else {
      _drawSoon();
    }
  }

  void _onMoved() {
    if (_needsDetail) _drawSoon();
  }

  void _drawSoon() {
    _soon?.cancel();
    _soon = Timer(_rest, () => unawaited(_draw()));
  }

  /// How many pixels the page has across when it is drawn as a whole.
  double get _wholeScale => math.min(_pixels, math.sqrt(_maxWhole / _size.height * _size.width));

  bool get _needsDetail => _pixels > _wholeScale * 1.05;

  Future<void> _draw() async {
    final wanted = ++_wanted;
    final scale = _wholeScale.round();
    if (_whole?.scale != scale) {
      final drawing = await _drawPart(const Rect.fromLTWH(0, 0, 1, 1), scale, wanted);
      if (!mounted || drawing == null) return;
      setState(() {
        _whole?.image.dispose();
        _whole = drawing;
      });
    }
    if (wanted != _wanted) return;
    if (!_needsDetail) {
      if (_detail != null) setState(_forgetDetail);
      return;
    }
    final inSight = widget.partInSight(widget.page);
    if (inSight == null) return;
    final all = _pixels.round();
    if (_detail case (image: _, :final part, :final scale)
        when scale == all && part.expandToInclude(inSight) == part) {
      return;
    }
    // A little more than what is in sight, so that not every small movement needs another one.
    final part = Rect.fromLTRB(
      inSight.left - inSight.width / 4,
      inSight.top - inSight.height / 4,
      inSight.right + inSight.width / 4,
      inSight.bottom + inSight.height / 4,
    ).intersect(const Rect.fromLTWH(0, 0, 1, 1));
    final drawing = await _drawPart(part, all, wanted);
    if (!mounted || drawing == null) return;
    setState(() {
      _forgetDetail();
      _detail = drawing;
    });
  }

  void _forgetDetail() {
    _detail?.image.dispose();
    _detail = null;
  }

  Future<_Drawing?> _drawPart(Rect part, int scale, int wanted) async {
    final width = math.max(1, scale);
    final height = math.max(1, (scale * _size.height / _size.width).round());
    final left = (part.left * width).floor();
    final top = (part.top * height).floor();
    final pixels = (
      left: left,
      top: top,
      width: math.max(1, math.min(width, (part.right * width).ceil()) - left),
      height: math.max(1, math.min(height, (part.bottom * height).ceil()) - top),
    );
    final bytes = await widget.document.draw(
      widget.page,
      width: width,
      height: height,
      part: pixels,
      isWanted: () => mounted && wanted == _wanted,
    );
    if (bytes == null || !mounted) return null;
    final image = await imageOf(bytes, pixels.width, pixels.height);
    if (!mounted) {
      image.dispose();
      return null;
    }
    return (
      image: image,
      part: Rect.fromLTWH(left / width, top / height, pixels.width / width, pixels.height / height),
      scale: scale,
    );
  }

  Future<void> _readText() async {
    _text = '';
    final text = await widget.document.textOf(widget.page);
    if (mounted) setState(() => _text = text);
  }

  @override
  Widget build(BuildContext context) {
    if (_text == null && SemanticsBinding.instance.semanticsEnabled) unawaited(_readText());
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return Semantics(
      label: [
        AppLocalizations.of(context).documentPage(widget.page),
        ?_text?.replaceAll(RegExp(r'\s+'), ' ').trim(),
      ].join('. '),
      child: LayoutBuilder(
        builder: (context, constraints) {
          _onSize(constraints.maxWidth * ratio);
          return RepaintBoundary(
            child: CustomPaint(
              size: constraints.biggest,
              painter: _PagePainter(
                [?_whole, ?_detail],
                isDark: widget.isDark,
                diagrams: widget.diagrams,
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PagePainter extends CustomPainter {
  const _PagePainter(this.drawings, {required this.isDark, required this.diagrams});

  final List<_Drawing> drawings;
  final bool isDark;
  final List<Rect> diagrams;

  /// White becomes the colour of dark paper, and black a light grey.
  static const _dark = ColorFilter.matrix([
    ...[-0.76, 0, 0, 0, 224],
    ...[0, -0.76, 0, 0, 224],
    ...[0, 0, -0.76, 0, 224],
    ...[0, 0, 0, 1, 0],
  ]);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = isDark ? PrintedPage.darkPaper : Colors.white,
    );
    for (final (:image, :part, scale: _) in drawings) {
      final to = _on(size, part);
      final all = Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble());
      final paint = Paint()..filterQuality = FilterQuality.medium;
      canvas.drawImageRect(
        image,
        all,
        to,
        isDark
            ? (Paint()
                ..filterQuality = FilterQuality.medium
                ..colorFilter = _dark)
            : paint,
      );
      if (!isDark) continue;
      for (final diagram in diagrams) {
        canvas
          ..save()
          ..clipRect(_on(size, diagram))
          ..drawImageRect(image, all, to, paint)
          ..restore();
      }
    }
  }

  static Rect _on(Size size, Rect part) => Rect.fromLTRB(
    part.left * size.width,
    part.top * size.height,
    part.right * size.width,
    part.bottom * size.height,
  );

  @override
  bool shouldRepaint(_PagePainter old) =>
      old.isDark != isDark || old.diagrams != diagrams || !_isSame(old.drawings);

  bool _isSame(List<_Drawing> others) =>
      others.length == drawings.length &&
      drawings.indexed.every((it) => identical(it.$2.image, others[it.$1].image));
}
