import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/editor_board.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// What a tap on a square does, while somebody sets up a position.
sealed class SetupTool {
  const SetupTool();
}

/// Pieces can be dragged.
final class HandTool extends SetupTool {
  const HandTool();
}

final class EraserTool extends SetupTool {
  const EraserTool();
}

final class PieceTool extends SetupTool {
  const PieceTool(this.piece);

  final Piece piece;

  @override
  bool operator ==(Object other) => other is PieceTool && other.piece == piece;

  @override
  int get hashCode => piece.hashCode;
}

/// All tools, in two rows: one for each colour. Pieces can also be dragged from here to the board.
class SetupTools extends StatelessWidget {
  const SetupTools({super.key, required this.selected, required this.onSelected});

  final SetupTool selected;

  /// Gets the hand if the tool is the [selected] one already.
  final ValueChanged<SetupTool> onSelected;

  @override
  Widget build(BuildContext context) {
    Widget button(SetupTool tool) => Expanded(
      child: _ToolButton(
        tool,
        isChosen: tool == selected,
        onTap: () => onSelected(tool == selected ? const HandTool() : tool),
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (side, other) in const [(Side.white, HandTool()), (Side.black, EraserTool())])
          Row(
            children: [
              button(other),
              for (final role in const [
                Role.king,
                Role.queen,
                Role.rook,
                Role.bishop,
                Role.knight,
                Role.pawn,
              ])
                button(PieceTool(Piece(color: side, role: role))),
            ],
          ),
      ],
    );
  }
}

class _ToolButton extends ConsumerWidget {
  const _ToolButton(this.tool, {required this.isChosen, required this.onTap});

  final SetupTool tool;
  final bool isChosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final square = ref.watch(boardDesignProvider).scheme.lightSquare;
    final name = switch (tool) {
      HandTool() => l10n.movePieces,
      EraserTool() => l10n.removePieces,
      PieceTool(piece: Piece(:final color, :final role)) => l10n.pieceOfSide(color.name, role.name),
    };
    return Semantics(
      button: true,
      selected: isChosen,
      label: name,
      excludeSemantics: true,
      onTap: onTap,
      child: Tooltip(
        message: name,
        child: Padding(
          padding: const EdgeInsets.all(1),
          child: InkWell(
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            onTap: onTap,
            child: Ink(
              height: 48,
              decoration: BoxDecoration(
                // Black pieces cannot be seen on a black screen, so they lie on a square of the board.
                color: switch (tool) {
                  PieceTool() => square,
                  _ => isChosen ? colors.secondaryContainer : null,
                },
                border: isChosen ? Border.all(color: colors.primary, width: 3) : null,
                borderRadius: const BorderRadius.all(Radius.circular(8)),
              ),
              child: Center(
                child: switch (tool) {
                  HandTool() => const Icon(Icons.pan_tool_outlined),
                  EraserTool() => const Icon(Icons.backspace_outlined),
                  PieceTool(:final piece) => EditorPiece(piece, size: 36),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
