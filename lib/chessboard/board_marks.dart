import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_sign.dart';

/// Leads from one square to another. The colour is that of the signs that it belongs to.
typedef BoardLink = ({Square from, Square to, Color color});

/// What the app points out on a board.
///
/// Everything has a light edge, because it has to stand out on squares and pieces of every colour.
@immutable
final class BoardMarks {
  const BoardMarks({
    this.signs = const {},
    this.moves = const {},
    this.lines = const {},
    this.inWords = '',
  });

  static const none = BoardMarks();

  /// What there is to say about each square, the most important first. There is room for two.
  final Map<Square, List<BoardSign>> signs;

  /// Moves that somebody could make, drawn as arrows.
  final Set<BoardLink> moves;

  /// Along which a piece acts through another one, drawn as dashed lines.
  final Set<BoardLink> lines;

  /// All of it, for screen readers.
  final String inWords;

  /// The same with nothing on [squares], where something else has to be seen. The words stay.
  BoardMarks clearOf(Set<Square> squares) {
    bool isElsewhere(BoardLink link) =>
        squares.intersection({link.from, link.to, ...between(link.from, link.to).squares}).isEmpty;
    return BoardMarks(
      signs: {
        for (final MapEntry(key: square, value: signs) in signs.entries)
          if (!squares.contains(square)) square: signs,
      },
      moves: {...moves.where(isElsewhere)},
      lines: {...lines.where(isElsewhere)},
      inWords: inWords,
    );
  }

  /// From back to front.
  Set<Shape> shapesOn(Side orientation) => {
    ...linesOn(orientation),
    ...movesAndSignsOn(orientation),
  };

  /// These belong below other arrows on the board, because they can lead along the same squares.
  Set<Shape> linesOn(Side orientation) => _linksOn(orientation, lines, isMove: false);

  Set<Shape> movesAndSignsOn(Side orientation) => {
    ..._linksOn(orientation, moves, isMove: true),
    for (final MapEntry(key: square, value: signs) in signs.entries)
      for (final (sign, corner) in [
        // Not in the other corners, where the coordinates are.
        (signs.elementAtOrNull(0), Alignment.topLeft),
        (signs.elementAtOrNull(1), Alignment.bottomRight),
      ])
        if (sign != null)
          CustomShape(
            orig: square,
            child: Align(
              alignment: corner,
              child: FractionallySizedBox(
                widthFactor: _signSize,
                heightFactor: _signSize,
                child: SignView(sign),
              ),
            ),
          ),
  };

  static Set<Shape> _linksOn(Side orientation, Set<BoardLink> links, {required bool isMove}) => {
    for (final (:from, :to, :color) in links)
      // A king that castles can end up where it was, in Chess960.
      if (from != to)
        CustomShape(
          orig: from,
          child: CustomPaint(
            painter: _LinkPainter(_distance(from, to, orientation), color, isMove: isMove),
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

/// An arrow or a dashed line. It begins on the square that it is painted on, and does not cover the pieces at
/// its ends.
class _LinkPainter extends CustomPainter {
  const _LinkPainter(this.distance, this.color, {required this.isMove});

  final Offset distance;
  final Color color;
  final bool isMove;

  static const _edge = Color(0xE6FFFFFF);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..translate(size.width / 2, size.height / 2)
      ..rotate(distance.direction)
      // From here on it leads to the right, and a square is as long as 1.
      ..scale(size.shortestSide);
    isMove ? _paintArrow(canvas) : _paintDashes(canvas);
  }

  void _paintArrow(Canvas canvas) {
    final tip = distance.distance - 0.15;
    final neck = tip - 0.32;
    final arrow = Path()
      ..addPolygon([
        const Offset(0.3, -0.06),
        Offset(neck, -0.06),
        Offset(neck, -0.18),
        Offset(tip, 0),
        Offset(neck, 0.18),
        Offset(neck, 0.06),
        const Offset(0.3, 0.06),
      ], true);
    canvas
      ..drawPath(
        arrow,
        Paint()
          ..color = _edge
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeWidth = 0.08,
      )
      ..drawPath(arrow, Paint()..color = color);
  }

  void _paintDashes(Canvas canvas) {
    const start = 0.35;
    final length = distance.distance - 2 * start;
    final dash = length / math.max(1, (length / 0.3).round());
    for (final (width, color) in [(0.13, _edge), (0.07, color)]) {
      final paint = Paint()
        ..color = color
        ..strokeWidth = width
        ..strokeCap = StrokeCap.round;
      for (var from = start; from < start + length - dash / 2; from += dash) {
        canvas.drawLine(Offset(from + dash * 0.2, 0), Offset(from + dash * 0.8, 0), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_LinkPainter old) =>
      old.distance != distance || old.color != color || old.isMove != isMove;
}
