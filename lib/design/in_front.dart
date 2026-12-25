import 'package:flutter/widgets.dart';

/// Tells the widgets below it whether a dialog is in front of them.
///
/// `ModalRoute.isCurrentOf` does not see those: every destination of the app has a navigator of its
/// own, and dialogs open in the one around it.
class InFront extends InheritedWidget {
  const InFront({super.key, required this.isInFront, required super.child});

  final bool isInFront;

  /// Whether the user can reach the widget with this [context], so it is neither hidden nor behind a
  /// dialog.
  static bool of(BuildContext context) =>
      TickerMode.valuesOf(context).enabled &&
      (context.dependOnInheritedWidgetOfExactType<InFront>()?.isInFront ?? true);

  @override
  bool updateShouldNotify(InFront oldWidget) => isInFront != oldWidget.isInFront;
}
