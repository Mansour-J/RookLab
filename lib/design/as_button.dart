import 'package:flutter/widgets.dart';

/// Lets screen readers say that [child] is a button, and read all of it at once. Flutter's own buttons
/// do that themselves, but its menu items do not, and nor does an `InkWell`.
class AsButton extends StatelessWidget {
  const AsButton({super.key, this.isSelected, required this.child});

  /// For a choice that is made, which can otherwise only be seen.
  final bool? isSelected;

  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(button: true, selected: isSelected, child: child),
  );
}
