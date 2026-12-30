import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/board_background.dart';
import 'package:rooklab/chessboard/board_marks.dart';
import 'package:rooklab/chessboard/drawing_layer.dart';
import 'package:rooklab/chessboard/edge_pieces.dart';
import 'package:rooklab/design/device_pixels.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/signals/signals.dart';

/// A chessboard that shows [position] and reports the moves made on it.
///
/// Only legal moves can be made. When a pawn reaches the last rank the board asks what to promote it
/// to, so the move passed to [onMove] is always complete. The board does not change by itself: it is
/// up to the caller to pass the new position.
///
/// It looks the way the user chose in the settings.
class BoardView extends ConsumerStatefulWidget {
  const BoardView({
    super.key,
    required this.position,
    required this.semanticLabel,
    this.lastMove,
    this.arrow,
    this.warning,
    this.marks = BoardMarks.none,
    this.drawings = const [],
    this.isDrawing = false,
    this.onDraw,
    this.orientation = Side.white,
    this.facing,
    this.borderRadius = const BorderRadius.all(Radius.circular(4)),
    this.isSilent = false,
    this.onMove,
    this.premove,
    this.onPremove,
    this.onIdleTap,
    this.onStep,
    this.canSwipe = false,
  });

  final Position position;

  /// Describes the board to a screen reader.
  final String semanticLabel;

  /// The move that led to [position], to highlight.
  final Move? lastMove;

  /// A move to suggest, shown as an arrow.
  final Move? arrow;

  /// A move that is bad for the user, or for whoever the board is about. Also an arrow.
  final Move? warning;

  /// What the app points out. It is added to what a screen reader says.
  final BoardMarks marks;

  /// The arrows and circles that people drew.
  final List<PgnCommentShape> drawings;

  /// Whether every touch draws, and pieces cannot be moved. The right mouse button always draws.
  final bool isDrawing;

  /// Called with the squares where a stroke began and ended. They are the same for a circle. Nothing can
  /// be drawn if this is null.
  final void Function(Square from, Square to)? onDraw;

  /// The side at the bottom of the board.
  final Side orientation;

  /// For whom the pieces stand upright, if two people sit on opposite sides of the board. While somebody can
  /// touch them, that is always the side to move. Null if they never turn.
  final Side? facing;

  /// How round the corners are. They are better left square where the board touches the edge of the
  /// screen.
  final BorderRadius borderRadius;

  /// Whether its moves are neither heard nor felt.
  final bool isSilent;

  /// Called with every move made. The pieces cannot be moved if this is null.
  final ValueChanged<Move>? onMove;

  /// The next move of the side that is not to move, which waits until it is.
  final Move? premove;

  /// Called when the user has chosen that move, and with null when they have dropped it. It can be any
  /// that the piece could ever make, because nobody knows the position it will be played in. A pawn becomes
  /// a queen. No move can be chosen ahead if this is null.
  final ValueChanged<Move?>? onPremove;

  /// Called after a tap, or a click with the left mouse button, that did nothing else: it neither chose
  /// a piece, nor let go of one, nor moved one, nor drew. Dragging is no tap.
  final VoidCallback? onIdleTap;

  /// Goes one move back, with -1, or on, with 1. The wheel of a mouse does that.
  final ValueChanged<int>? onStep;

  /// Whether swiping calls [onStep] as well. Only for a board on which no piece can be moved.
  final bool canSwipe;

  @override
  ConsumerState<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends ConsumerState<BoardView> {
  /// Stands out on every board, and is not a colour that says how good a move is.
  static const _arrowColor = Color(0xCC1B3FA6);

  static const _warningColor = Color(0xCCB3261E);

  late final _controller = ChessboardController(game: _gameData())
    ..premove = widget.premove
    ..premoveNotifier.addListener(_onPremoveChange);

  /// The side with the pieces that the user can touch now, if any.
  Side? get _side {
    final BoardView(:position, :onMove, :onPremove) = widget;
    if (onMove != null) return position.turn;
    return onPremove == null ? null : position.turn.opposite;
  }

  GameData _gameData({bool canMove = true}) {
    final BoardView(:position, :lastMove, :onMove, :onPremove, :facing) = widget;
    return GameData(
      fen: position.fen,
      lastMove: lastMove,
      playerSide: switch (null) {
        _ when canMove && onMove != null => PlayerSide.both,
        _ when canMove && onPremove != null =>
          position.turn == Side.white ? PlayerSide.black : PlayerSide.white,
        _ => PlayerSide.none,
      },
      // The pieces turn to this side. It means nothing else while nobody can touch them.
      sideToMove: _side == null ? facing ?? position.turn : position.turn,
      validMoves: makeLegalMoves(position),
      kingSquareInCheck: position.isCheck ? position.board.kingOf(position.turn) : null,
    );
  }

  /// Every board does this, so that a move sounds and feels the same everywhere.
  void _signalChange(Position previous) {
    final BoardView(:position, :lastMove) = widget;
    final signals = ref.read(signalsProvider);
    if (lastMove != null && position.isAfter(lastMove, previous)) {
      signals.giveMove(
        // A pawn that is taken en passant is not on the square of the move.
        isCapture: position.board.occupied.size < previous.board.occupied.size,
        isCheck: position.isCheck,
      );
    } else {
      signals.give(Signal.select);
    }
  }

  /// How far the wheel was turned since the last step.
  double _turned = 0;

  /// The least that is a step. A mouse turns by more at once, and a touchpad by much less.
  static const _oneStep = 40.0;

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent || widget.onStep == null) return;
    // Otherwise the page would scroll at the same time.
    GestureBinding.instance.pointerSignalResolver.register(event, (event) {
      final by = (event as PointerScrollEvent).scrollDelta.dy;
      if (by.sign != _turned.sign) _turned = 0;
      _turned += by;
      if (_turned.abs() < _oneStep) return;
      widget.onStep?.call(_turned.sign.toInt());
      _turned = 0;
    });
  }

  /// As with the pages of a book: to the left is on.
  void _onSwipe(DragEndDetails details) {
    final speed = details.primaryVelocity ?? 0;
    if (speed != 0) widget.onStep?.call(speed < 0 ? 1 : -1);
  }

  /// Whether no piece is chosen, and nobody is asked what a pawn becomes.
  ///
  /// The board does not tell others what is chosen, but its controller knows. We keep our own copy of
  /// the package, so this cannot change behind our back.
  bool get _isIdle =>
      // ignore: invalid_use_of_internal_member
      _controller.highlightNotifier.selected == null &&
      // ignore: invalid_use_of_internal_member
      _controller.pendingPromotionNotifier.value == null;

  /// Whether that was so just before the board was touched.
  bool _wasIdle = false;

  /// The touch that is a tap if nothing else comes of it.
  PointerDownEvent? _tap;

  int _pointers = 0;

  /// The board has already dealt with [event], and called [_onTouched] before that.
  void _onPointerDown(PointerDownEvent event) {
    _pointers++;
    _tap = _pointers == 1 && event.buttons == kPrimaryButton && _wasIdle && _isIdle ? event : null;
    _wasIdle = false;
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (_tap case final tap? when (event.position - tap.position).distance > kTouchSlop) {
      _tap = null;
    }
  }

  void _onPointerEnd(PointerEvent event) {
    if (_pointers > 0) _pointers--;
    final isTap = event is PointerUpEvent && event.pointer == _tap?.pointer;
    _tap = null;
    if (isTap) widget.onIdleTap?.call();
  }

  void _onTouched(Square square) {
    _wasIdle = _isIdle;
    if (_side == null || widget.isSilent) return;
    if (widget.position.board.sideAt(square) == _side) {
      ref.read(signalsProvider).give(Signal.select);
    }
  }

  /// The board changes this by itself when the user touches it.
  void _onPremoveChange() {
    final premove = _controller.premove;
    if (premove == widget.premove) return;
    if (premove != null && !widget.isSilent) ref.read(signalsProvider).give(Signal.select);
    widget.onPremove?.call(premove);
  }

  /// Whether the user has a piece in their hand, or has chosen one, while the other side makes its move. Then
  /// they can go on with it, unless it was taken.
  bool _isStillHeld(BoardView oldWidget) {
    if (oldWidget.onPremove == null || widget.onMove == null) return false;
    // ignore: invalid_use_of_internal_member
    final square = _controller.highlightNotifier.selected;
    return square != null &&
        widget.position.turn != oldWidget.position.turn &&
        widget.position.board.pieceAt(square) == oldWidget.position.board.pieceAt(square);
  }

  @override
  void didUpdateWidget(BoardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.position != widget.position && !widget.isSilent) {
      _signalChange(oldWidget.position);
    }
    if (oldWidget.position != widget.position ||
        oldWidget.lastMove != widget.lastMove ||
        oldWidget.facing != widget.facing ||
        (oldWidget.onMove == null) != (widget.onMove == null) ||
        (oldWidget.onPremove == null) != (widget.onPremove == null)) {
      // A selected piece and an unanswered question about promotion belong to the old position. The board
      // only forgets them when the pieces cannot be moved.
      if (!_isStillHeld(oldWidget)) _controller.updatePosition(_gameData(canMove: false));
      _controller.updatePosition(_gameData());
    }
    _controller.premove = widget.premove;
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
    final hasMouse = context.hasMouse;
    const defaults = ChessboardSettings();
    final design = ref.watch(boardDesignProvider);
    final hasRim = ref.watch(boardBorderProvider);
    final hasCoordinates = ref.watch(coordinatesProvider);
    final settings = ChessboardSettings(
      colorScheme: design.scheme,
      pieceAssets: ref.watch(pieceDesignProvider).assets,
      enableCoordinates: hasCoordinates && !hasRim,
      animationDuration: Motion.of(context, ref.watch(moveSpeedProvider).duration),
      borderRadius: hasRim ? BorderRadius.zero : widget.borderRadius,
      enablePremoves: widget.onPremove != null,
      pieceOrientationBehavior: widget.facing == null
          ? PieceOrientationBehavior.facingUser
          : PieceOrientationBehavior.sideToPlay,
      dragFeedbackScale: hasMouse ? 1.1 : defaults.dragFeedbackScale,
      dragFeedbackOffset: hasMouse ? Offset.zero : defaults.dragFeedbackOffset,
      dragTargetKind: hasMouse ? DragTargetKind.square : defaults.dragTargetKind,
    );

    final view = Semantics(
      container: true,
      label: [
        widget.semanticLabel,
        if (widget.marks.inWords case final words when words.isNotEmpty) words,
      ].join('. '),
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            final rim = hasRim ? BoardRim.widthFor(width) : 0.0;
            final size = context.wholePixels((width - 2 * rim) / 8) * 8;
            final margin = context.wholePixels((width - size) / 2);
            final board = Container(
              alignment: Alignment.topLeft,
              padding: EdgeInsets.only(left: margin, top: margin),
              child: EdgePieces(
                pieces: switch (_side) {
                  null => SquareSet.empty,
                  final side => widget.position.board.bySide(side),
                },
                orientation: widget.orientation,
                child: DrawingLayer(
                  size: size,
                  orientation: widget.orientation,
                  isOn: widget.isDrawing,
                  onDraw: widget.onDraw,
                  child: Listener(
                    onPointerDown: _onPointerDown,
                    onPointerMove: _onPointerMove,
                    onPointerUp: _onPointerEnd,
                    onPointerCancel: _onPointerEnd,
                    child: Chessboard(
                      size: size,
                      controller: _controller,
                      orientation: widget.orientation,
                      onTouchedSquare: _onTouched,
                      onMove: (move, {viaDragAndDrop}) => widget.onMove?.call(move),
                      settings: settings,
                      shapes: {
                        ...widget.marks.linesOn(widget.orientation),
                        for (final drawing in widget.drawings) drawing.onBoard,
                        for (final (move, color) in [
                          (widget.warning, _warningColor),
                          (widget.arrow, _arrowColor),
                        ])
                          // A king that castles can end up where it was, in Chess960.
                          if (move case NormalMove(:final from, :final to) when from != to)
                            Arrow(color: color, orig: from, dest: to),
                        ...widget.marks.movesAndSignsOn(widget.orientation),
                      },
                    ),
                  ),
                ),
              ),
            );
            if (!hasRim) return board;
            return Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: widget.borderRadius,
                    child: BoardRim(
                      design,
                      width: margin,
                      coordinates: hasCoordinates,
                      orientation: widget.orientation,
                    ),
                  ),
                ),
                board,
              ],
            );
          },
        ),
      ),
    );
    if (widget.onStep == null) return view;
    return Listener(
      onPointerSignal: _onPointerSignal,
      child: widget.canSwipe ? GestureDetector(onHorizontalDragEnd: _onSwipe, child: view) : view,
    );
  }
}

extension on Position {
  /// Whether [move] led here from [previous]. Otherwise the user went back, or somewhere else.
  bool isAfter(Move move, Position previous) {
    if (previous.turn == turn) return false;
    bool leadsHere(Move move) =>
        previous.isLegal(move) && previous.playUnchecked(move).board == board;
    // In Chess960 the king can castle to a square to which it could also just go, or stay where it is.
    return leadsHere(move) ||
        move is NormalMove &&
            previous.board.kingOf(previous.turn) == move.from &&
            previous.castles.castlingRights.squares.any(
              (rook) => leadsHere(NormalMove(from: move.from, to: rook)),
            );
  }
}
