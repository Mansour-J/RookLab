import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/board_view.dart';

/// A board that shows the settings. It plays a move when the speed changes, to show that too.
class BoardPreview extends ConsumerStatefulWidget {
  const BoardPreview({super.key});

  @override
  ConsumerState<BoardPreview> createState() => _BoardPreviewState();
}

class _BoardPreviewState extends ConsumerState<BoardPreview> {
  static final _opening = readGame(
    '1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Ba4 Nf6 5. O-O Be7 6. Re1 b5 7. Bb3 d6 8. c3 O-O',
  ).game.toEnd();

  Game _game = _opening.goTo(_opening.moves[4]);

  @override
  Widget build(BuildContext context) {
    ref.listen(
      moveSpeedProvider,
      (_, _) => setState(() => _game = _game.isAtEnd ? _game.toStart() : _game.forward()),
    );
    return ExcludeSemantics(
      child: BoardView(
        isSilent: true,
        position: _game.position,
        lastMove: _game.moves.lastOrNull?.onBoard,
        semanticLabel: '',
      ),
    );
  }
}
