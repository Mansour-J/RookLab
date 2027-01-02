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
    this.ringed = SquareSet.empty,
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

  /// The squares with a ring around them.
  final SquareSet ringed;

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
            child: CustomPaint(
              foregroundPainter: SquareRings(ringed, orientation: orientation),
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
                  colorScheme: ref.watch(boardDesignProvider).scheme,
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
    ),
  );
}

/// Rings around some squares of a board, in colours that stand out from every board.
class SquareRings extends CustomPainter {
  const SquareRings(this.squares, {required this.orientation});

  final SquareSet squares;
  final Side orientation;

  @override
  void paint(Canvas canvas, Size size) {
    final side = size.width / 8;
    for (final square in squares.squares) {
      final (column, row) = orientation == Side.white
          ? (square.file, 7 - square.rank)
          : (7 - square.file, square.rank);
      final place = Rect.fromLTWH(column * side, row * side, side, side).deflate(side * 0.06);
      final ring = RRect.fromRectAndRadius(place, Radius.circular(side * 0.16));
      final paint = Paint()..style = PaintingStyle.stroke;
      canvas
        ..drawRRect(
          ring,
          paint
            ..color = const Color(0xFF1B1B1B)
            ..strokeWidth = side * 0.1,
        )
        ..drawRRect(
          ring,
          paint
            ..color = const Color(0xFFFFC107)
            ..strokeWidth = side * 0.06,
        );
    }
  }

  @override
  bool shouldRepaint(SquareRings oldDelegate) =>
      oldDelegate.squares != squares || oldDelegate.orientation != orientation;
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
