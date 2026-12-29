import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_sign.dart';

/// A straight line along which a piece acts, through another one.
typedef BoardLine = ({Square from, Square to, Color color});

/// What the app points out on a board.
@immutable
final class BoardMarks {
  const BoardMarks({
    this.signs = const {},
    this.moves = const {},
    this.lines = const [],
    this.inWords = '',
  });

  static const none = BoardMarks();

  /// What there is to say about each square, the most important first. There is room for two.
  final Map<Square, List<BoardSign>> signs;

  /// Moves that are bad for whoever the board is about, drawn as arrows.
  final Set<NormalMove> moves;

  final List<BoardLine> lines;

  /// All of it, for screen readers.
  final String inWords;

  static const moveColor = Color(0xCCB3261E);

  /// Thinner than the arrows of an analysis, which say what was played and what was better.
  static const _arrowScale = 0.6;

  /// From back to front. The corners are the two in which there never is a coordinate.
  Set<Shape> shapesOn(Side orientation) => {
    for (final (:from, :to, :color) in lines)
      CustomShape(
        orig: from,
        child: CustomPaint(painter: _LinePainter(_distance(from, to, orientation), color)),
      ),
    for (final NormalMove(:from, :to) in moves)
      if (from != to) Arrow(color: moveColor, orig: from, dest: to, scale: _arrowScale),
    for (final MapEntry(key: square, value: signs) in signs.entries)
      for (final (index, sign) in signs.take(2).indexed)
        CustomShape(
          orig: square,
          child: Align(
            alignment: index == 0 ? Alignment.topLeft : Alignment.bottomRight,
            child: FractionallySizedBox(
              widthFactor: _signSize,
              heightFactor: _signSize,
              child: SignView(sign),
            ),
          ),
        ),
  };

  /// As a part of a square.
  static const _signSize = 0.42;

  /// In squares, as seen from the side of [orientation].
  static Offset _distance(Square from, Square to, Side orientation) {
    final distance = Offset((to.file - from.file).toDouble(), (from.rank - to.rank).toDouble());
    return orientation == Side.white ? distance : -distance;
  }
}

/// A dashed line that begins on the square it is painted on, and leaves the pieces at its ends alone.
class _LinePainter extends CustomPainter {
  const _LinePainter(this.distance, this.color);

  final Offset distance;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final square = size.shortestSide;
    final direction = distance / distance.distance;
    final start = size.center(Offset.zero) + direction * square * 0.35;
    final length = (distance.distance - 0.7) * square;
    final dashes = math.max(1, (length / (square * 0.3)).round());
    final step = length / dashes;
    for (final (width, paintColor) in [(0.13, const Color(0xCCFFFFFF)), (0.07, color)]) {
      final paint = Paint()
        ..color = paintColor
        ..strokeWidth = square * width
        ..strokeCap = StrokeCap.round;
      for (var i = 0; i < dashes; i++) {
        canvas.drawLine(
          start + direction * step * (i + 0.2),
          start + direction * step * (i + 0.8),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.distance != distance || old.color != color;
}
