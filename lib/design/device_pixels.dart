import 'package:flutter/widgets.dart';

extension DevicePixels on BuildContext {
  /// The largest length up to [length] that is a whole number of device pixels.
  ///
  /// What starts or ends halfway a pixel gets a blurred edge. On a board that shows, as faint lines
  /// between all the squares.
  double wholePixels(double length) {
    final pixelRatio = MediaQuery.devicePixelRatioOf(this);
    return (length * pixelRatio).floorToDouble() / pixelRatio;
  }
}
