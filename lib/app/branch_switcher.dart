import 'package:flutter/widgets.dart';
import 'package:rooklab/design/motion.dart';

/// Shows one branch of the navigation and keeps the others as they were left.
///
/// A new branch fades in. Sliding would suggest that the destinations lie next to each other.
class BranchSwitcher extends StatefulWidget {
  const BranchSwitcher({super.key, required this.currentIndex, required this.branches});

  final int currentIndex;
  final List<Widget> branches;

  @override
  State<BranchSwitcher> createState() => _BranchSwitcherState();
}

class _BranchSwitcherState extends State<BranchSwitcher> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, value: 1);
  late final _opacity = CurvedAnimation(parent: _controller, curve: Curves.easeOut);

  @override
  void didUpdateWidget(BranchSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currentIndex != widget.currentIndex) {
      _controller
        ..duration = Motion.of(context, Motion.standard)
        ..forward(from: 0);
    }
  }

  @override
  void dispose() {
    _opacity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: _opacity,
    child: IndexedStack(
      index: widget.currentIndex,
      children: [
        for (final (index, branch) in widget.branches.indexed)
          TickerMode(enabled: index == widget.currentIndex, child: branch),
      ],
    ),
  );
}
