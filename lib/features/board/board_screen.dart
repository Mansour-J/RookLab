import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/board/board_header.dart';
import 'package:rooklab/features/board/board_panel.dart';

/// A board for playing through a game, for both sides.
class BoardScreen extends StatelessWidget {
  const BoardScreen({super.key, required this.onBack});

  /// Leads to the page that opened the board.
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final Size(:width, :shortestSide) = MediaQuery.sizeOf(context);
    // Held upright, a phone has no width to spare.
    final fillsWidth = WindowSize.forWidth(width) == WindowSize.compact;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: switch (WindowSize.forWidth(shortestSide)) {
            _ when fillsWidth => EdgeInsets.zero,
            WindowSize.compact => const EdgeInsets.all(8),
            _ => const EdgeInsets.all(24),
          },
          child: BoardPanel(
            header: BoardHeader(onBack: onBack),
            radius: fillsWidth ? 0 : 4,
          ),
        ),
      ),
    );
  }
}
