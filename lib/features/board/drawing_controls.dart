import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chessboard/drawing_layer.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Chooses the colour in which to draw on the board. Takes the place of the other buttons.
class DrawingControls extends ConsumerWidget {
  const DrawingControls(this.pen, {super.key});

  final CommentShapeColor pen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final controller = ref.read(boardControllerProvider.notifier);
    final hasDrawings = ref.watch(
      boardControllerProvider.select((state) => state.game.current.drawings.isNotEmpty),
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          for (final color in CommentShapeColor.values)
            Expanded(
              child: IconButton(
                onPressed: () => controller.take(color),
                isSelected: color == pen,
                tooltip: switch (color) {
                  CommentShapeColor.green => l10n.colorGreen,
                  CommentShapeColor.red => l10n.colorRed,
                  CommentShapeColor.yellow => l10n.colorYellow,
                  CommentShapeColor.blue => l10n.colorBlue,
                },
                icon: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: DrawingOnBoard.colorOf(color).withValues(alpha: 1),
                    // Dark colours would not be seen on a black screen.
                    border: Border.all(
                      color: color == pen ? colors.primary : colors.outline,
                      width: color == pen ? 3 : 1,
                    ),
                  ),
                  child: const SizedBox.square(dimension: 26),
                ),
              ),
            ),
          Expanded(
            child: IconButton(
              onPressed: hasDrawings ? controller.clearDrawings : null,
              tooltip: l10n.clearDrawings,
              icon: const Icon(Icons.layers_clear_outlined),
            ),
          ),
          Expanded(
            child: IconButton(
              onPressed: () => controller.take(null),
              tooltip: l10n.stopDrawing,
              icon: const Icon(Icons.check),
            ),
          ),
        ],
      ),
    );
  }
}
