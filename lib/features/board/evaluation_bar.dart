import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/features/board/analysis.dart';
import 'package:rooklab/features/board/board_controller.dart';

/// Shows who is better at a glance: the more of it is white, the better for White.
///
/// Upright beside a board, White's part is on the side where White sits. Flat above a board, it is
/// always on the left.
class EvaluationBar extends ConsumerStatefulWidget {
  const EvaluationBar({super.key});

  static const white = Color(0xFFF7F7F5);
  static const black = Color(0xFF33393A);

  @override
  ConsumerState<EvaluationBar> createState() => _EvaluationBarState();
}

class _EvaluationBarState extends ConsumerState<EvaluationBar> {
  /// Stays as it was until the engine knows more about a new position.
  double _share = 0.5;

  @override
  Widget build(BuildContext context) {
    final analysis = ref.watch(analysisProvider);
    _share = analysis.evaluation?.best.score.winningChances ?? _share;
    final isFlipped = ref.watch(
      boardControllerProvider.select((state) => state.orientation == Side.black),
    );

    // The panel says the same in words.
    return ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isUpright = constraints.maxHeight > constraints.maxWidth;
          return DecoratedBox(
            position: DecorationPosition.foreground,
            decoration: BoxDecoration(
              border: isUpright ? Border.all(color: Theme.of(context).colorScheme.outline) : null,
              borderRadius: BorderRadius.circular(isUpright ? 4 : 0),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(isUpright ? 4 : 0),
              child: ColoredBox(
                color: EvaluationBar.black,
                child: TweenAnimationBuilder(
                  tween: Tween(end: _share),
                  duration: Motion.of(context, Motion.standard),
                  curve: Curves.easeOut,
                  builder: (context, share, child) => FractionallySizedBox(
                    alignment: switch ((isUpright, isFlipped)) {
                      (false, _) => Alignment.centerLeft,
                      (true, false) => Alignment.bottomCenter,
                      (true, true) => Alignment.topCenter,
                    },
                    widthFactor: isUpright ? 1 : share,
                    heightFactor: isUpright ? share : 1,
                    child: child,
                  ),
                  child: const ColoredBox(color: EvaluationBar.white),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
