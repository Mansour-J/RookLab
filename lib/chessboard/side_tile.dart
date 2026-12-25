import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_style.dart';
import 'package:rooklab/design/motion.dart';

/// A square of the board with the king of one side on it, to go with a text about that side.
///
/// Shows "½" when there is no side, which is how a draw is written.
class SideTile extends StatelessWidget {
  const SideTile({super.key, required this.side});

  final Side? side;

  static const _size = 40.0;

  @override
  Widget build(BuildContext context) {
    final colors = BoardStyle.colors;
    final Widget content = switch (side) {
      final side? => PieceWidget(
        piece: Piece(color: side, role: Role.king),
        size: _size - 6,
        pieceAssets: BoardStyle.pieces,
      ),
      null => Text(
        '½',
        style: Theme.of(context).textTheme.titleLarge?.copyWith(color: colors.lightSquare),
        textScaler: TextScaler.noScaling,
      ),
    };
    return ExcludeSemantics(
      child: Container(
        width: _size,
        height: _size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.darkSquare,
          borderRadius: const BorderRadius.all(Radius.circular(8)),
        ),
        child: AnimatedSwitcher(
          duration: Motion.of(context, Motion.quick),
          child: KeyedSubtree(key: ValueKey(side), child: content),
        ),
      ),
    );
  }
}
