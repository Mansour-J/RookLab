import 'package:material_ui/material_ui.dart';

extension PointerKind on BuildContext {
  /// Whether this platform is used with a mouse and a keyboard, rather than with fingers.
  ///
  /// A mouse needs smaller targets, does not cover what it points at, and can hover. This goes by the
  /// platform and not by what is connected, so that the layout does not change while it is used.
  bool get hasMouse => switch (Theme.of(this).platform) {
    TargetPlatform.windows || TargetPlatform.macOS || TargetPlatform.linux => true,
    TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.fuchsia => false,
  };
}
