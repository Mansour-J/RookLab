import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Goes through moves with the wheel of a mouse.
class WheelSteps extends StatefulWidget {
  const WheelSteps({super.key, required this.onStep, required this.child});

  /// Goes one move back, with -1, or on, with 1. Without it, the wheel does what it does elsewhere.
  final ValueChanged<int>? onStep;

  final Widget child;

  @override
  State<WheelSteps> createState() => _WheelStepsState();
}

class _WheelStepsState extends State<WheelSteps> {
  /// How far the wheel was turned since the last step.
  double _turned = 0;

  /// The least that is a step. A mouse turns by more at once, and a touchpad by much less.
  static const _oneStep = 40.0;

  void _onSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || widget.onStep == null) return;
    // Otherwise the page would scroll at the same time.
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final by = (event as PointerScrollEvent).scrollDelta.dy;
      if (by.sign != _turned.sign) _turned = 0;
      _turned += by;
      if (_turned.abs() < _oneStep) return;
      widget.onStep?.call(_turned.sign.toInt());
      _turned = 0;
    });
  }

  @override
  Widget build(BuildContext context) => Listener(onPointerSignal: _onSignal, child: widget.child);
}
