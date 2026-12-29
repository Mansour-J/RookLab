import 'package:flutter/widgets.dart';

/// How much horizontal room the window has. The limits are those of Material 3, which tells more
/// sizes apart than we need.
///
/// Decides the navigation. Within a screen, prefer a [LayoutBuilder], which tells how much room there
/// really is.
enum WindowSize {
  /// Phones held upright.
  compact(0),

  /// Tablets, small desktop windows, and phones held sideways.
  medium(600),

  /// Desktop windows.
  large(1200);

  const WindowSize(this.minWidth);

  final double minWidth;

  static WindowSize of(BuildContext context) => forWidth(MediaQuery.widthOf(context));

  /// The same without a context, for what is not a widget.
  static WindowSize get current {
    final window = WidgetsBinding.instance.platformDispatcher.implicitView;
    return window == null ? compact : forWidth(window.physicalSize.width / window.devicePixelRatio);
  }

  static WindowSize forWidth(double width) =>
      values.lastWhere((size) => width >= size.minWidth, orElse: () => compact);
}
