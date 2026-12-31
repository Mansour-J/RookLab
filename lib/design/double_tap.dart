import 'dart:async';

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// Keeps the second tap of a double tap from doing something, where there is another button in the same place by then.
class DoubleTapGuard {
  Timer? _timer;

  /// To be called when the button has changed.
  void begin() {
    _timer?.cancel();
    _timer = Timer(kDoubleTapTimeout, () => _timer = null);
  }

  /// Does [action], unless the button has only just changed.
  void run(VoidCallback action) {
    if (_timer == null) action();
  }

  bool get _isOn => _timer != null;

  void dispose() => _timer?.cancel();
}

/// Takes the second tap for all that is in the [child], where a whole page has changed.
class DoubleTapShield extends SingleChildRenderObjectWidget {
  const DoubleTapShield(this.guard, {super.key, super.child});

  final DoubleTapGuard guard;

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderShield(guard);
}

/// It asks the guard at each tap, so that nothing is built again when the moment is over.
class _RenderShield extends RenderProxyBox {
  _RenderShield(this._guard);

  final DoubleTapGuard _guard;

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      _guard._isOn ? size.contains(position) : super.hitTest(result, position: position);
}
