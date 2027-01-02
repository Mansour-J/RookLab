import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/open_on_board.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/setup/position_draft.dart';
import 'package:rooklab/setup/setup_board.dart';
import 'package:rooklab/setup/setup_tool.dart';

/// Lets the user put pieces on a board, to look for diagrams with them. Null if they change their mind.
Future<Board?> showPiecesDialog(BuildContext context, {Board? board}) => showDialog<Board>(
  context: context,
  builder: (context) => WindowSize.of(context) == WindowSize.compact
      ? Dialog.fullscreen(child: _PiecesDialog(board ?? Board.empty))
      : Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: _PiecesDialog(board ?? Board.empty),
          ),
        ),
);

class _PiecesDialog extends ConsumerStatefulWidget {
  const _PiecesDialog(this.board);

  final Board board;

  @override
  ConsumerState<_PiecesDialog> createState() => _PiecesDialogState();
}

class _PiecesDialogState extends ConsumerState<_PiecesDialog> {
  late PositionDraft _draft = PositionDraft(board: widget.board);
  SetupTool _tool = const HandTool();

  void _show(Board board) => setState(() => _draft = PositionDraft(board: board));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final buttons = OverflowBar(
      alignment: MainAxisAlignment.end,
      overflowAlignment: OverflowBarAlignment.end,
      spacing: 8,
      children: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(
          onPressed: _draft.board.occupied.isEmpty
              ? null
              : () => Navigator.pop(context, _draft.board),
          child: Text(l10n.documentSearchDiagrams),
        ),
      ],
    );
    final others = Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      children: [
        TextButton.icon(
          onPressed: () => _show(ref.read(gameOnBoardProvider).position.board),
          icon: const Icon(Icons.grid_on_outlined),
          label: Text(l10n.documentFromBoard),
        ),
        TextButton.icon(
          onPressed: () => _show(Board.empty),
          icon: const Icon(Icons.clear_all),
          label: Text(l10n.emptyBoard),
        ),
      ],
    );
    return SafeArea(
      child: Padding(
        // Seven buttons beside each other need all of the width of a small phone.
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth > constraints.maxHeight * 1.2;
            final side = isWide
                ? math.min(constraints.maxHeight, constraints.maxWidth / 2)
                // The rest needs about as much, and all of it scrolls if it is more.
                : math.min(constraints.maxWidth, math.max(200.0, constraints.maxHeight - 280));
            final board = Center(
              child: SizedBox.square(
                dimension: side,
                child: SetupBoard(
                  key: const ValueKey('setup'),
                  draft: _draft,
                  orientation: Side.white,
                  tool: _tool,
                  onChanged: (draft) => setState(() => _draft = draft),
                ),
              ),
            );
            final rest = [
              const SizedBox(height: 8),
              SetupTools(selected: _tool, onSelected: (tool) => setState(() => _tool = tool)),
              const SizedBox(height: 8),
              others,
              const SizedBox(height: 8),
              buttons,
            ];
            if (!isWide) {
              return SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [board, ...rest]),
              );
            }
            return Row(
              children: [
                board,
                const SizedBox(width: 16),
                Expanded(
                  child: SingleChildScrollView(child: Column(children: rest)),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
