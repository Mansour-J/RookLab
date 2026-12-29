import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart' show Move, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/board_marks.dart';
import 'package:rooklab/design/device_pixels.dart';

/// A small picture of a position, which cannot be played on. Screen readers skip it.
class MiniBoard extends ConsumerWidget {
  const MiniBoard({
    super.key,
    required this.fen,
    required this.size,
    this.lastMove,
    this.marks = BoardMarks.none,
    this.orientation = Side.white,
  });

  final String fen;
  final double size;
  final Move? lastMove;
  final BoardMarks marks;
  final Side orientation;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ExcludeSemantics(
    child: IgnorePointer(
      child: RepaintBoundary(
        child: StaticChessboard(
          size: context.wholePixels(size / 8) * 8,
          orientation: orientation,
          fen: fen,
          lastMove: lastMove,
          shapes: marks.shapesOn(orientation),
          settings: StaticChessboardSettings(
            colorScheme: ref.watch(boardDesignProvider).scheme,
            pieceAssets: ref.watch(pieceDesignProvider).assets,
            borderRadius: const BorderRadius.all(Radius.circular(6)),
            animationDuration: Duration.zero,
          ),
        ),
      ),
    ),
  );
}
