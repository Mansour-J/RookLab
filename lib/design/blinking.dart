import 'dart:async';

import 'package:flutter/widgets.dart';

/// Draws the eye to [child], a button with round ends: it blinks for a while, and has a ring around it.
///
/// It blinks slowly and not for ever, because that disturbs many people. If the user asked the system to
/// reduce motion, there is only the ring.
class Blinking extends StatefulWidget {
  const Blinking({super.key, required this.color, required this.child});

  final Color color;
  final Widget child;

  @override
  State<Blinking> createState() => _BlinkingState();
}

class _BlinkingState extends State<Blinking> with SingleTickerProviderStateMixin {
  static const _times = 12;

  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );
  late final _opacity = Tween(
    begin: 1.0,
    end: 0.25,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  bool _hasStarted = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 0;
    } else if (!_hasStarted) {
      _hasStarted = true;
      // There and back. The last frame can come a little before the end.
      unawaited(
        _controller.repeat(reverse: true, count: _times * 2).then((_) => _controller.value = 0),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: ShapeDecoration(
      shape: StadiumBorder(side: BorderSide(color: widget.color, width: 3)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(6),
      child: FadeTransition(opacity: _opacity, child: widget.child),
    ),
  );
}
