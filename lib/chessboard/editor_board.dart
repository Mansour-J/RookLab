import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/edge_pieces.dart';
import 'package:rooklab/design/device_pixels.dart';
import 'package:rooklab/design/pointer.dart';

/// A board on which every piece can go anywhere.
class EditorBoard extends ConsumerWidget {
  const EditorBoard({
    super.key,
    required this.board,
    required this.orientation,
    required this.semanticLabel,
    required this.onMove,
    required this.onRemove,
    required this.onDrop,
    this.onPaint,
  });

  final Board board;
  final Side orientation;
  final String semanticLabel;

  /// A piece was dragged to another square.
  final void Function(Square from, Square to) onMove;

  /// A piece was dragged off the board.
  final ValueChanged<Square> onRemove;

  /// A piece from an [EditorPiece] was dropped.
  final void Function(Square square, Piece piece) onDrop;

  /// If this is not null, a tap or a stroke over a square calls it, and pieces cannot be dragged.
  final ValueChanged<Square>? onPaint;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Semantics(
    container: true,
    label: semanticLabel,
    // To tap a square needs eyes. Others can load a position as text.
    excludeSemantics: true,
    child: AspectRatio(
      aspectRatio: 1,
      child: LayoutBuilder(
        builder: (context, constraints) => Center(
          child: EdgePieces(
            pieces: onPaint == null ? board.occupied : SquareSet.full,
            orientation: orientation,
            child: ChessboardEditor(
              size: context.wholePixels(constraints.maxWidth / 8) * 8,
              orientation: orientation,
              pieces: {for (final (square, piece) in board.pieces) square: piece},
              pointerMode: onPaint == null ? EditorPointerMode.drag : EditorPointerMode.edit,
              onEditedSquare: onPaint,
              onDiscardedPiece: onRemove,
              onDroppedPiece: (from, to, piece) =>
                  from == null ? onDrop(to, piece) : onMove(from, to),
              settings: ChessboardSettings(
                colorScheme: ref.watch(boardColorsProvider).scheme,
                pieceAssets: ref.watch(pieceDesignProvider).assets,
                enableCoordinates: ref.watch(coordinatesProvider),
                dragFeedbackScale: context.hasMouse ? 1.1 : 2,
                dragFeedbackOffset: context.hasMouse ? Offset.zero : const Offset(0, -1),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// A piece to drag onto an [EditorBoard].
class EditorPiece extends ConsumerWidget {
  const EditorPiece(this.piece, {super.key, required this.size});

  final Piece piece;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assets = ref.watch(pieceDesignProvider).assets;
    return Draggable<Piece>(
      data: piece,
      dragAnchorStrategy: pointerDragAnchorStrategy,
      feedback: PieceDragFeedback(
        piece: piece,
        squareSize: size,
        pieceAssets: assets,
        scale: context.hasMouse ? 1.1 : 2,
        offset: context.hasMouse ? Offset.zero : const Offset(0, -1),
      ),
      child: PieceWidget(piece: piece, size: size, pieceAssets: assets),
    );
  }
}
