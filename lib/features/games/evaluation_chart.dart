import 'package:dartchess/dartchess.dart' show Side;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/notation/evaluation_bar.dart';

/// Who was better during a game: the more of it is white, the better for White. Leads to the move that
/// is tapped.
class EvaluationChart extends StatelessWidget {
  const EvaluationChart({
    super.key,
    required this.report,
    required this.index,
    required this.onSelected,
  });

  final GameReport report;

  /// The position to mark, counted from the start of the game.
  final int index;

  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => Semantics(
    label: AppLocalizations.of(context).chartDescription,
    child: LayoutBuilder(
      builder: (context, constraints) {
        void select(Offset position) {
          final moves = report.moves.length;
          if (moves == 0) return;
          final share = (position.dx / constraints.maxWidth).clamp(0, 1);
          onSelected((share * moves).round());
        }

        return GestureDetector(
          // The list of moves does the same for screen readers.
          excludeFromSemantics: true,
          onTapDown: (details) => select(details.localPosition),
          onHorizontalDragUpdate: (details) => select(details.localPosition),
          child: ClipRRect(
            borderRadius: const BorderRadius.all(Radius.circular(8)),
            child: CustomPaint(
              foregroundPainter: _FramePainter(Theme.of(context).colorScheme.outline),
              size: Size(constraints.maxWidth, 96),
              painter: _ChartPainter(report, index),
            ),
          ),
        );
      },
    ),
  );
}

/// A thin line around the chart, which may have the same colour as the page.
class _FramePainter extends CustomPainter {
  const _FramePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawRRect(
    RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)).deflate(0.5),
    Paint()
      ..style = PaintingStyle.stroke
      ..color = color,
  );

  @override
  bool shouldRepaint(_FramePainter old) => old.color != color;
}

class _ChartPainter extends CustomPainter {
  _ChartPainter(this.report, this.index);

  final GameReport report;
  final int index;

  static const _middle = Color(0xFF8A9290);
  static const _marker = Color(0xFFD98A1F);
  static const _mistake = Color(0xFFDD7A1E);
  static const _blunder = Color(0xFFD93A30);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = EvaluationBar.black);
    final chances = [
      report.start.score.winningChances,
      for (final move in report.moves) move.after.score.winningChances,
    ];
    double x(int index) => chances.length == 1 ? 0 : size.width * index / (chances.length - 1);
    // A little more than the size, so that a decided game does not look like an empty chart.
    double y(double chances) => size.height * (0.97 - 0.94 * chances);

    final white = Path()..moveTo(0, size.height);
    for (final (index, value) in chances.indexed) {
      white.lineTo(x(index), y(value));
    }
    white
      ..lineTo(size.width, y(chances.last))
      ..lineTo(size.width, size.height)
      ..close();
    canvas
      ..drawPath(white, Paint()..color = EvaluationBar.white)
      ..drawLine(
        Offset(0, size.height / 2),
        Offset(size.width, size.height / 2),
        Paint()..color = _middle,
      )
      ..drawRect(
        Rect.fromCenter(
          center: Offset(x(index).clamp(1.5, size.width - 1.5), size.height / 2),
          width: 3,
          height: size.height,
        ),
        Paint()..color = _marker,
      );

    final outline = Paint()..color = EvaluationBar.white;
    for (final (index, move) in report.moves.indexed) {
      final color = switch (move.judgement) {
        Judgement.blunder => _blunder,
        Judgement.mistake => _mistake,
        _ => null,
      };
      if (color == null) continue;
      final center = Offset(
        x(index + 1).clamp(5, size.width - 5),
        y(chances[index + 1]).clamp(5, size.height - 5),
      );
      // White's mistakes are round, and Black's are square.
      if (move.node.side == Side.white) {
        canvas
          ..drawCircle(center, 5, outline)
          ..drawCircle(center, 3.5, Paint()..color = color);
      } else {
        canvas
          ..drawRect(Rect.fromCircle(center: center, radius: 4.5), outline)
          ..drawRect(Rect.fromCircle(center: center, radius: 3), Paint()..color = color);
      }
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) => !identical(old.report, report) || old.index != index;
}
