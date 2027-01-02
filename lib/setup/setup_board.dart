import 'package:dartchess/dartchess.dart';
import 'package:flutter/widgets.dart';
import 'package:rooklab/chessboard/editor_board.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/position_words.dart';
import 'package:rooklab/setup/position_draft.dart';
import 'package:rooklab/setup/setup_tool.dart';

/// The board on which somebody sets up a position with a [tool].
class SetupBoard extends StatelessWidget {
  const SetupBoard({
    super.key,
    required this.draft,
    required this.orientation,
    required this.tool,
    required this.onChanged,
    this.ringed = SquareSet.empty,
  });

  final PositionDraft draft;
  final Side orientation;
  final SetupTool tool;
  final ValueChanged<PositionDraft> onChanged;

  /// The squares to look at.
  final SquareSet ringed;

  @override
  Widget build(BuildContext context) {
    final piece = switch (tool) {
      PieceTool(:final piece) => piece,
      _ => null,
    };
    return EditorBoard(
      board: draft.board,
      orientation: orientation,
      semanticLabel: draft.board.inWords(AppLocalizations.of(context)),
      ringed: ringed,
      onMove: (from, to) => onChanged(draft.move(from, to)),
      onRemove: (square) => onChanged(draft.put(square, null)),
      onDrop: (square, piece) => onChanged(draft.put(square, piece)),
      onPaint: tool is HandTool
          ? null
          : (square) {
              // A stroke begins with a tap on the same square.
              if (draft.board.pieceAt(square) == piece) return;
              onChanged(draft.put(square, piece));
              SelectionFeedback.give(context);
            },
    );
  }
}
