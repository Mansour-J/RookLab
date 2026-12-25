import 'package:flutter/widgets.dart';

/// Animation lengths, so that things of the same kind move at the same speed.
abstract final class Motion {
  /// A small change in place, such as a line of text.
  static const quick = Duration(milliseconds: 140);

  /// A change of screen, or a chess piece moving.
  static const standard = Duration(milliseconds: 220);

  /// [duration], or nothing at all if the user asked the system to reduce motion.
  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}
