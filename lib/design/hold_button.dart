import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// A button for a step, which goes on step by step while it is held down, as a key does.
class HoldButton extends StatefulWidget {
  const HoldButton({super.key, required this.icon, required this.label, required this.onPressed});

  final IconData icon;

  /// What it does, for screen readers and for a mouse that waits on it.
  final String label;

  /// Null if there is no further step.
  final VoidCallback? onPressed;

  @override
  State<HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<HoldButton> {
  /// Longer than a tap takes.
  static const _wait = Duration(milliseconds: 450);

  static const _pace = Duration(milliseconds: 110);

  Timer? _timer;

  /// Whether the steps went on, so that letting go is not another one.
  bool _wentOn = false;

  Offset _start = Offset.zero;

  void _onDown(PointerDownEvent event) {
    _stop();
    _wentOn = false;
    _start = event.position;
    if (event.buttons != kPrimaryButton) return;
    _timer = Timer(_wait, () {
      _wentOn = true;
      _step(null);
      _timer = Timer.periodic(_pace, _step);
    });
  }

  void _step(Timer? _) {
    if (widget.onPressed case final onPressed? when mounted) {
      onPressed();
    } else {
      _stop();
    }
  }

  void _stop() {
    _timer?.cancel();
    _timer = null;
  }

  void _onPressed() {
    if (!_wentOn) widget.onPressed?.call();
  }

  void _onUp() {
    _stop();
    // The button hears of it after this. At the last step it does not, and the next press can come from a keyboard.
    scheduleMicrotask(() => _wentOn = false);
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: _onDown,
    onPointerMove: (event) {
      if ((event.position - _start).distance > kTouchSlop) _stop();
    },
    onPointerUp: (_) => _onUp(),
    onPointerCancel: (_) => _onUp(),
    // Otherwise the name and the button are two things for screen readers.
    child: MergeSemantics(
      child: Tooltip(
        message: widget.label,
        // Holding it does something else. A mouse still shows it.
        triggerMode: TooltipTriggerMode.manual,
        child: IconButton(
          onPressed: widget.onPressed == null ? null : _onPressed,
          icon: Icon(widget.icon),
        ),
      ),
    ),
  );
}
