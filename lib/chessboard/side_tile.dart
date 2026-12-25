import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/design/motion.dart';

/// A square of the board with the king of one side on it, to go with a text about that side.
///
/// Shows "½" when there is no side, which is how a draw is written.
class SideTile extends ConsumerWidget {
  const SideTile({super.key, required this.side});

  final Side? side;

  static const _size = 40.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = ref.watch(boardColorsProvider);
    final Widget content = switch (side) {
      final side? => PieceWidget(
        piece: Piece(color: side, role: Role.king),
        size: _size - 6,
        pieceAssets: ref.watch(pieceDesignProvider).assets,
      ),
      null => Text(
        '½',
        // Large, because its digits are only half as high as others.
        style: Theme.of(context).textTheme.titleLarge?.copyWith(color: colors.light, fontSize: 28),
        textScaler: TextScaler.noScaling,
      ),
    };
    return ExcludeSemantics(
      child: Container(
        width: _size,
        height: _size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: colors.dark,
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
