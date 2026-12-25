import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:rooklab/design/in_front.dart';

/// Lets people drag the [pieces] at the edges of the screen, where a swipe means "back" on Android.
///
/// Android lets an app have at most 200 dp of the height of each edge. That is not enough for a whole
/// board, so this only asks for the squares with a piece that can be dragged.
class EdgePieces extends StatelessWidget {
  const EdgePieces({
    super.key,
    required this.pieces,
    required this.orientation,
    required this.child,
  });

  /// Where the pieces are that can be dragged.
  final SquareSet pieces;

  /// The side at the bottom of the board.
  final Side orientation;

  /// The board, without anything around it.
  final Widget child;

  @override
  Widget build(BuildContext context) => defaultTargetPlatform == TargetPlatform.android
      ? _EdgePieces(
          pieces: InFront.of(context) ? pieces : SquareSet.empty,
          orientation: orientation,
          // Without this gesture, such as with buttons for navigation, these are zero.
          gestures: MediaQuery.systemGestureInsetsOf(context),
          screenWidth: MediaQuery.widthOf(context),
          pixelRatio: MediaQuery.devicePixelRatioOf(context),
          child: child,
        )
      : child;
}

class _EdgePieces extends SingleChildRenderObjectWidget {
  const _EdgePieces({
    required this.pieces,
    required this.orientation,
    required this.gestures,
    required this.screenWidth,
    required this.pixelRatio,
    super.child,
  });

  final SquareSet pieces;
  final Side orientation;
  final EdgeInsets gestures;
  final double screenWidth;
  final double pixelRatio;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderEdgePieces(this);

  @override
  void updateRenderObject(BuildContext context, _RenderEdgePieces renderObject) =>
      renderObject.widget = this;
}

class _RenderEdgePieces extends RenderProxyBox {
  _RenderEdgePieces(this._widget);

  static const _channel = MethodChannel('app.rooklab/back_gesture');

  /// What every board asks for, in device pixels. Android has one list for the whole window.
  static final _areas = <_RenderEdgePieces, List<Rect>>{};

  _EdgePieces _widget;
  set widget(_EdgePieces widget) {
    _widget = widget;
    _updateAfterFrame();
  }

  var _isUpdating = false;

  /// Only then everything is in its place.
  void _updateAfterFrame() {
    if (_isUpdating) return;
    _isUpdating = true;
    SchedulerBinding.instance.addPostFrameCallback((_) {
      _isUpdating = false;
      if (attached) _ask(_edgeSquares());
    });
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    super.paint(context, offset);
    // The board may have moved.
    _updateAfterFrame();
  }

  @override
  void detach() {
    super.detach();
    _ask(const []);
  }

  /// The squares of the pieces where the gesture could start, up to the edge of the screen.
  List<Rect> _edgeSquares() {
    final _EdgePieces(:pieces, :orientation, :gestures, :screenWidth, :pixelRatio) = _widget;
    final board = localToGlobal(Offset.zero);
    final length = size.width / 8;
    final areas = <Rect>[];
    for (final square in pieces.squares) {
      final (column, row) = orientation == Side.white
          ? (square.file, 7 - square.rank)
          : (7 - square.file, square.rank);
      final top = board.dy + row * length;
      var left = board.dx + column * length;
      var right = left + length;
      // While a page slides in, squares can be outside the screen.
      final isAtLeft = gestures.left > 0 && left < gestures.left;
      final isAtRight = gestures.right > 0 && right > screenWidth - gestures.right;
      if (!isAtLeft && !isAtRight) continue;
      if (isAtLeft) left = 0;
      if (isAtRight) right = screenWidth;
      areas.add(
        Rect.fromLTRB(
          left * pixelRatio,
          top * pixelRatio,
          right * pixelRatio,
          (top + length) * pixelRatio,
        ),
      );
    }
    return areas;
  }

  void _ask(List<Rect> areas) {
    if (listEquals(areas, _areas[this] ?? const [])) return;
    if (areas.isEmpty) {
      _areas.remove(this);
    } else {
      _areas[this] = areas;
    }
    unawaited(
      _channel.invokeMethod('exclude', [
        for (final Rect(:left, :top, :right, :bottom) in _areas.values.expand((areas) => areas))
          [left.round(), top.round(), right.round(), bottom.round()],
      ]),
    );
  }
}
