import 'dart:async';

import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter/widgets.dart' show VoidCallback;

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

  void dispose() => _timer?.cancel();
}
