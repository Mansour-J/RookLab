import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_style.dart';
import 'package:rooklab/design/device_pixels.dart';
import 'package:rooklab/design/motion.dart';

/// A chessboard that shows [position] and reports the moves made on it.
///
/// Only legal moves can be made. When a pawn reaches the last rank the board asks what to promote it
/// to, so the move passed to [onMove] is always complete. The board does not change by itself: it is
/// up to the caller to pass the new position.
class BoardView extends StatefulWidget {
  const BoardView({
    super.key,
    required this.position,
    required this.semanticLabel,
    this.lastMove,
    this.orientation = Side.white,
    this.onMove,
  });

  final Position position;

  /// Describes the board to a screen reader.
  final String semanticLabel;

  /// The move that led to [position], to highlight.
  final Move? lastMove;

  /// The side at the bottom of the board.
  final Side orientation;

  /// Called with every move made. The pieces cannot be moved if this is null.
  final ValueChanged<Move>? onMove;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> {
  late final _controller = ChessboardController(game: _gameData());

  GameData _gameData() {
    final BoardView(:position, :lastMove, :onMove) = widget;
    return GameData(
      fen: position.fen,
      lastMove: lastMove,
      playerSide: onMove == null ? PlayerSide.none : PlayerSide.both,
      sideToMove: position.turn,
      validMoves: makeLegalMoves(position),
      kingSquareInCheck: position.isCheck ? position.board.kingOf(position.turn) : null,
    );
  }

  @override
  void didUpdateWidget(BoardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position != widget.position ||
        oldWidget.lastMove != widget.lastMove ||
        (oldWidget.onMove == null) != (widget.onMove == null)) {
      _controller.updatePosition(_gameData());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // A finger hides the piece it drags, so chessground enlarges the piece and lifts it above the
    // finger. A mouse pointer does not need that.
    final hasMouse = switch (Theme.of(context).platform) {
      TargetPlatform.windows || TargetPlatform.macOS || TargetPlatform.linux => true,
      TargetPlatform.android || TargetPlatform.iOS || TargetPlatform.fuchsia => false,
    };
    const defaults = ChessboardSettings();

    return Semantics(
      container: true,
      label: widget.semanticLabel,
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = context.wholePixels(constraints.maxWidth / 8) * 8;
            final margin = context.wholePixels((constraints.maxWidth - size) / 2);
            return Container(
              alignment: Alignment.topLeft,
              padding: EdgeInsets.only(left: margin, top: margin),
              child: Chessboard(
                size: size,
                controller: _controller,
                orientation: widget.orientation,
                onMove: (move, {viaDragAndDrop}) => widget.onMove?.call(move),
                settings: ChessboardSettings(
                  colorScheme: BoardStyle.colors,
                  pieceAssets: BoardStyle.pieces,
                  borderRadius: const BorderRadius.all(Radius.circular(4)),
                  animationDuration: Motion.of(context, Motion.standard),
                  enablePremoves: false,
                  dragFeedbackScale: hasMouse ? 1.1 : defaults.dragFeedbackScale,
                  dragFeedbackOffset: hasMouse ? Offset.zero : defaults.dragFeedbackOffset,
                  dragTargetKind: hasMouse ? DragTargetKind.square : defaults.dragTargetKind,
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
