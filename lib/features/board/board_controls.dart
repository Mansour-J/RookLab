import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/board/board_command.dart';

/// Steps through the game, and turns the board around.
class BoardControls extends StatelessWidget {
  const BoardControls({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 4),
    child: Row(
      children: [
        Expanded(child: BoardCommandButton(BoardCommand.toStart)),
        Expanded(child: BoardCommandButton(BoardCommand.back)),
        Expanded(child: BoardCommandButton(BoardCommand.forward)),
        Expanded(child: BoardCommandButton(BoardCommand.toEnd)),
        Expanded(child: BoardCommandButton(BoardCommand.flip)),
      ],
    ),
  );
}
